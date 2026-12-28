// The client half of tools/test_mqtt.py: listens to two topics with Tweak/RCMQTT.m and prints what arrives.
#import "../Tweak/RCMQTT.h"
#import <sys/resource.h>

void SRLog(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *line = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    printf("log %s\n", line.UTF8String);
}

static double cpu(void) {
    struct rusage use;
    getrusage(RUSAGE_SELF, &use);
    return use.ru_utime.tv_sec + use.ru_stime.tv_sec + (use.ru_utime.tv_usec + use.ru_stime.tv_usec) / 1e6;
}

static void check(BOOL right, const char *what) { printf("%s %s\n", right ? "ok" : "FAILED", what); }

int main(int argc, char **argv) {
    @autoreleasepool {
        setvbuf(stdout, NULL, _IOLBF, 0);
        NSInteger port = atoi(argv[1]);
        check(RCMQTTTopicMatches(@"a/+/c", @"a/b/c") && !RCMQTTTopicMatches(@"a/+/c", @"a/b/d"), "+ matches one level");
        check(RCMQTTTopicMatches(@"a/#", @"a/b/c") && RCMQTTTopicMatches(@"#", @"a") && !RCMQTTTopicMatches(@"a/#", @"b/c"), "# matches the rest");
        check(!RCMQTTTopicMatches(@"a/b", @"a/b/c") && !RCMQTTTopicMatches(@"a/b/c", @"a/b"), "lengths have to match");
        NSError *error = nil;
        check(RCMQTTPublish(@"127.0.0.1", port, nil, nil, @"pub", nil, nil, &error), "test the connection");
        check(RCMQTTPublish(@"127.0.0.1", port, @"me", @"secret", @"pub", @"out/ü", @"héllo", &error), "publish");
        check(!RCMQTTPublish(@"127.0.0.1", port, @"wrong", @"secret", @"pub", @"x", @"y", &error) && [error.localizedDescription containsString:@"code 5"], "refused password");
        check(!RCMQTTPublish(@"127.0.0.1", 1, nil, nil, @"pub", @"x", @"y", &error), "nothing listening");
        void (^show)(NSString *, NSString *) = ^(NSString *topic, NSString *payload) {
            printf("message %s %s\n", topic.UTF8String, payload.length > 40 ? [NSString stringWithFormat:@"(%lu)", (unsigned long)payload.length].UTF8String : payload.UTF8String);
        };
        RCMQTTStart(@"127.0.0.1", port, nil, nil, @"sub", @[ @"in/one", @"in/two" ], show);
        sleep(atoi(argv[2]));
        printf("cpu %.2f\n", cpu());
        RCMQTTStart(@"127.0.0.1", port, nil, nil, @"sub", @[ @"in/two", @"in/one" ], show); // the same: nothing happens
        sleep(1);
        RCMQTTStart(@"127.0.0.1", port, nil, nil, @"again", @[ @"in/one" ], show);
        sleep(2);
        RCMQTTStop();
        sleep(1);
        printf("stopped\n");
        sleep(1);
    }
    return 0;
}
