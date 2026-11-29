#import <Foundation/Foundation.h>

// Arriving at / leaving a place (loc_arrive_<id>, loc_leave_<id>): see RCLocationTriggers.m
BOOL RCIsLocationTriggerKey(NSString *key);
// After every config load: starts, moves or stops watching the places (main thread)
void RCLocationTriggersConfigChanged(NSDictionary *triggers);
// `rc places`: the permission and each place being watched
NSString *RCLocationTriggersStatus(void);
