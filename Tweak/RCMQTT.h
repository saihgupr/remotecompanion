#import <Foundation/Foundation.h>

// A small MQTT 3.1.1 client: publishing one message, and listening to topics for MQTT triggers.

// Connects, publishes and disconnects. topic nil only tests the connection.
BOOL RCMQTTPublish(NSString *host, NSInteger port, NSString *user, NSString *pass, NSString *clientId, NSString *topic, NSString *payload, NSError **error);

// Listens in the background until RCMQTTStop or the next start, connecting again when the connection is lost.
// Does nothing when it already listens with the same settings: brokers send stored messages again on every
// connection, which would run their triggers again. received is called on the listener's own queue.
void RCMQTTStart(NSString *host, NSInteger port, NSString *user, NSString *pass, NSString *clientId, NSArray<NSString *> *topics, void (^received)(NSString *topic, NSString *payload));
void RCMQTTStop(void);

// Whether a topic matches a subscription, with its + and # wildcards
BOOL RCMQTTTopicMatches(NSString *subscription, NSString *topic);
