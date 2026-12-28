#import "RCMQTT.h"
#import <arpa/inet.h>
#import <errno.h>
#import <fcntl.h>
#import <netdb.h>
#import <pthread.h>
#import <sys/select.h>
#import <sys/socket.h>
#import <unistd.h>

// From Tweak.x
void SRLog(NSString *format, ...);

static const NSTimeInterval kRCMQTTPingInterval = 45; // the broker is told 60

#pragma mark - Packets

static void rcmqtt_append_length(NSMutableData *data, NSUInteger length) {
    do {
        uint8_t digit = length % 128;
        length /= 128;
        if (length > 0) digit |= 128;
        [data appendBytes:&digit length:1];
    } while (length > 0);
}

static void rcmqtt_append_text(NSMutableData *data, NSString *text) {
    NSData *utf8 = [text ?: @"" dataUsingEncoding:NSUTF8StringEncoding];
    uint16_t length = htons((uint16_t)utf8.length);
    [data appendBytes:&length length:2];
    [data appendData:utf8];
}

static BOOL rcmqtt_send(int sock, uint8_t type, NSData *body) {
    NSMutableData *packet = [NSMutableData dataWithBytes:&type length:1];
    rcmqtt_append_length(packet, body.length);
    if (body) [packet appendData:body];
    const uint8_t *bytes = packet.bytes;
    for (size_t sent = 0; sent < packet.length;) {
        ssize_t n = send(sock, bytes + sent, packet.length - sent, 0);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return NO;
        sent += (size_t)n;
    }
    return YES;
}

static BOOL rcmqtt_read(int sock, void *buffer, size_t length) {
    for (size_t got = 0; got < length;) {
        ssize_t n = recv(sock, (uint8_t *)buffer + got, length - got, 0);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return NO;
        got += (size_t)n;
    }
    return YES;
}

typedef NS_ENUM(NSInteger, RCMQTTRead) { RCMQTTReadPacket, RCMQTTReadNothing, RCMQTTReadClosed };

// The next packet, whole. Nothing: none came before the socket's timeout.
static RCMQTTRead rcmqtt_next(int sock, uint8_t *type, NSData **body) {
    ssize_t n = recv(sock, type, 1, 0);
    // 0 is a connection the broker closed. errno is only set below 0.
    if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR)) return RCMQTTReadNothing;
    if (n <= 0) return RCMQTTReadClosed;
    NSUInteger length = 0;
    uint8_t digit = 128;
    for (int i = 0; digit & 128; i++) {
        if (i == 4 || !rcmqtt_read(sock, &digit, 1)) return RCMQTTReadClosed;
        length |= (NSUInteger)(digit & 127) << (7 * i);
    }
    NSMutableData *data = [NSMutableData data];
    uint8_t chunk[4096];
    while (data.length < length) {
        size_t part = MIN(sizeof(chunk), length - data.length);
        if (!rcmqtt_read(sock, chunk, part)) return RCMQTTReadClosed;
        [data appendBytes:chunk length:part];
    }
    *body = data;
    return RCMQTTReadPacket;
}

#pragma mark - Connecting

static NSError *rcmqtt_error(NSInteger code, NSString *text) {
    return [NSError errorWithDomain:@"RCMQTT" code:code userInfo:@{ NSLocalizedDescriptionKey: text }];
}

// A socket the broker accepted, or -1. The timeout in seconds is for connecting, and for each read and write after it.
static int rcmqtt_connect(NSString *host, NSInteger port, NSString *user, NSString *pass, NSString *clientId, int timeout, NSError **error) {
    if (!host.length) {
        if (error) *error = rcmqtt_error(-1, @"Host is empty");
        return -1;
    }
    if (port <= 0) port = 1883;
    struct addrinfo hints = { .ai_family = AF_UNSPEC, .ai_socktype = SOCK_STREAM, .ai_protocol = IPPROTO_TCP }, *found = NULL;
    int failed = getaddrinfo(host.UTF8String, [NSString stringWithFormat:@"%ld", (long)port].UTF8String, &hints, &found);
    if (failed || !found) {
        if (error) *error = rcmqtt_error(-3, [NSString stringWithFormat:@"Could not resolve host: %s", gai_strerror(failed)]);
        return -1;
    }
    int sock = -1;
    for (struct addrinfo *address = found; address && sock < 0; address = address->ai_next) {
        sock = socket(address->ai_family, address->ai_socktype, address->ai_protocol);
        if (sock < 0) continue;
        fcntl(sock, F_SETFD, FD_CLOEXEC);
        int on = 1;
        setsockopt(sock, SOL_SOCKET, SO_NOSIGPIPE, &on, sizeof(on)); // writing to a closed connection mustn't end SpringBoard
        int flags = fcntl(sock, F_GETFL, 0);
        fcntl(sock, F_SETFL, flags | O_NONBLOCK);
        BOOL connected = connect(sock, address->ai_addr, address->ai_addrlen) == 0;
        if (!connected && errno == EINPROGRESS && sock < FD_SETSIZE) {
            fd_set writable;
            FD_ZERO(&writable);
            FD_SET(sock, &writable);
            struct timeval wait = { timeout, 0 };
            int problem = 0;
            socklen_t size = sizeof(problem);
            connected = select(sock + 1, NULL, &writable, NULL, &wait) == 1 &&
                getsockopt(sock, SOL_SOCKET, SO_ERROR, &problem, &size) == 0 && problem == 0;
        }
        if (connected) {
            fcntl(sock, F_SETFL, flags);
        } else {
            close(sock);
            sock = -1;
        }
    }
    freeaddrinfo(found);
    if (sock < 0) {
        if (error) *error = rcmqtt_error(-4, [NSString stringWithFormat:@"Could not connect to %@:%ld", host, (long)port]);
        return -1;
    }
    struct timeval wait = { timeout, 0 };
    setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &wait, sizeof(wait));
    setsockopt(sock, SOL_SOCKET, SO_SNDTIMEO, &wait, sizeof(wait));

    NSMutableData *hello = [NSMutableData data];
    rcmqtt_append_text(hello, @"MQTT");
    // Version 3.1.1, a clean session with the user and password when they're set, and 60 seconds between messages
    uint8_t options[] = { 4, (uint8_t)(0x02 | (user.length ? 0x80 : 0) | (pass.length ? 0x40 : 0)), 0, 60 };
    [hello appendBytes:options length:sizeof(options)];
    rcmqtt_append_text(hello, clientId);
    if (user.length) rcmqtt_append_text(hello, user);
    if (pass.length) rcmqtt_append_text(hello, pass);

    uint8_t type = 0;
    NSData *answer = nil;
    BOOL answered = rcmqtt_send(sock, 0x10, hello) && rcmqtt_next(sock, &type, &answer) == RCMQTTReadPacket && type == 0x20 && answer.length >= 2;
    uint8_t refused = answered ? ((const uint8_t *)answer.bytes)[1] : 0;
    if (answered && !refused) return sock;
    close(sock);
    if (error) *error = rcmqtt_error(-5, refused ? [NSString stringWithFormat:@"Broker rejected connection (code %d)", refused] : @"Invalid CONNACK from broker");
    return -1;
}

#pragma mark - Publishing

BOOL RCMQTTPublish(NSString *host, NSInteger port, NSString *user, NSString *pass, NSString *clientId, NSString *topic, NSString *payload, NSError **error) {
    int sock = rcmqtt_connect(host, port, user, pass, clientId.length ? clientId : @"RemoteCompanion", 5, error);
    if (sock < 0) return NO;
    BOOL sent = YES;
    if (topic.length) {
        NSMutableData *message = [NSMutableData data];
        rcmqtt_append_text(message, topic);
        [message appendData:[payload ?: @"" dataUsingEncoding:NSUTF8StringEncoding]];
        sent = rcmqtt_send(sock, 0x30, message);
        if (!sent && error) *error = rcmqtt_error(-6, @"Could not send the message");
    }
    rcmqtt_send(sock, 0xE0, nil);
    close(sock);
    return sent;
}

#pragma mark - Listening

static pthread_mutex_t g_lock = PTHREAD_MUTEX_INITIALIZER; // for the three below
static uint64_t g_generation; // a listener runs while this is still its own
static NSArray *g_settings;   // what the running listener was started with, nil when stopped
static int g_sock = -1;       // the listener's: only it closes the socket, others shut it down

static BOOL rcmqtt_is_current(uint64_t generation) {
    pthread_mutex_lock(&g_lock);
    BOOL current = generation == g_generation;
    pthread_mutex_unlock(&g_lock);
    return current;
}

// Ends the listener for one with other settings (nil = none). 0 when these are the ones it has: it goes on
static uint64_t rcmqtt_replace_listener(NSArray *settings) {
    pthread_mutex_lock(&g_lock);
    uint64_t next = 0;
    if (!settings || ![settings isEqualToArray:g_settings]) {
        g_settings = settings;
        next = ++g_generation;
        if (g_sock >= 0) shutdown(g_sock, SHUT_RDWR);
    }
    pthread_mutex_unlock(&g_lock);
    return next;
}

static void rcmqtt_wait(uint64_t generation, int seconds) {
    for (int i = 0; i < seconds && rcmqtt_is_current(generation); i++) sleep(1);
}

static void rcmqtt_receive(NSData *body, uint8_t type, void (^received)(NSString *, NSString *)) {
    const uint8_t *bytes = body.bytes;
    if (body.length < 2) return;
    NSUInteger topicLength = (NSUInteger)bytes[0] << 8 | bytes[1], start = 2 + topicLength + ((type >> 1) & 3 ? 2 : 0); // a packet id above QoS 0
    if (body.length < start) return;
    NSString *topic = [[NSString alloc] initWithBytes:bytes + 2 length:topicLength encoding:NSUTF8StringEncoding];
    NSString *payload = [[NSString alloc] initWithBytes:bytes + start length:body.length - start encoding:NSUTF8StringEncoding] ?: @"";
    if (!topic) return;
    SRLog(@"[MQTT Sub] Received PUBLISH on '%@' (payload: '%@')", topic, payload);
    received(topic, payload);
}

// Until the connection is lost or another listener takes over
static void rcmqtt_listen(int sock, uint64_t generation, NSArray<NSString *> *topics, void (^received)(NSString *, NSString *)) {
    NSMutableData *request = [NSMutableData dataWithBytes:(uint8_t[]){ 0, 1 } length:2]; // the packet id
    for (NSString *topic in topics) {
        rcmqtt_append_text(request, topic);
        [request appendBytes:(uint8_t[]){ 0 } length:1]; // QoS 0
    }
    if (!rcmqtt_send(sock, 0x82, request)) return;
    NSTimeInterval lastPing = NSProcessInfo.processInfo.systemUptime;
    while (rcmqtt_is_current(generation)) {
        @autoreleasepool {
            uint8_t type = 0;
            NSData *body = nil;
            RCMQTTRead read = rcmqtt_next(sock, &type, &body);
            if (read == RCMQTTReadClosed) return;
            if (read == RCMQTTReadPacket && type >> 4 == 3 && rcmqtt_is_current(generation)) rcmqtt_receive(body, type, received);
            NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
            if (now - lastPing >= kRCMQTTPingInterval) {
                if (!rcmqtt_send(sock, 0xC0, nil)) return;
                lastPing = now;
            }
        }
    }
}

void RCMQTTStart(NSString *host, NSInteger port, NSString *user, NSString *pass, NSString *clientId, NSArray<NSString *> *topics, void (^received)(NSString *topic, NSString *payload)) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("com.pizzaman.rc.mqtt_sub", DISPATCH_QUEUE_SERIAL); });
    uint64_t generation = rcmqtt_replace_listener(@[ host, @(port), user ?: @"", pass ?: @"", clientId, [NSSet setWithArray:topics] ]);
    if (!generation) return;
    dispatch_async(queue, ^{
        while (rcmqtt_is_current(generation)) {
            @autoreleasepool {
                SRLog(@"[MQTT Sub] Connecting to %@:%ld...", host, (long)port);
                NSError *error = nil;
                int sock = rcmqtt_connect(host, port, user, pass, clientId, 10, &error);
                if (sock < 0) {
                    SRLog(@"[MQTT Sub] %@. Retrying in 10s...", error.localizedDescription);
                    rcmqtt_wait(generation, 10);
                    continue;
                }
                pthread_mutex_lock(&g_lock);
                BOOL current = generation == g_generation;
                if (current) g_sock = sock;
                pthread_mutex_unlock(&g_lock);
                if (current) {
                    SRLog(@"[MQTT Sub] Connected! Subscribing to %lu topics...", (unsigned long)topics.count);
                    rcmqtt_listen(sock, generation, topics, received);
                }
                pthread_mutex_lock(&g_lock);
                if (current) g_sock = -1;
                close(sock);
                pthread_mutex_unlock(&g_lock);
                if (rcmqtt_is_current(generation)) {
                    SRLog(@"[MQTT Sub] Connection lost. Reconnecting in 5s...");
                    rcmqtt_wait(generation, 5);
                }
            }
        }
    });
}

void RCMQTTStop(void) {
    rcmqtt_replace_listener(nil);
}

BOOL RCMQTTTopicMatches(NSString *subscription, NSString *topic) {
    if (!subscription || !topic) return NO;
    NSArray<NSString *> *wanted = [subscription componentsSeparatedByString:@"/"], *parts = [topic componentsSeparatedByString:@"/"];
    for (NSUInteger i = 0; i < wanted.count; i++) {
        if ([wanted[i] isEqualToString:@"#"]) return YES;
        if (i >= parts.count) return NO;
        if (![wanted[i] isEqualToString:@"+"] && ![wanted[i] isEqualToString:parts[i]]) return NO;
    }
    return wanted.count == parts.count;
}
