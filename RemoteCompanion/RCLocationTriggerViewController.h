#import <UIKit/UIKit.h>

// Creates or edits a Location trigger: arriving at a place, or leaving it.
// Keys: loc_arrive_<id> / loc_leave_<id>; the place is kept in the trigger's data as
// place = { name, latitude, longitude, radius }. SpringBoard watches it (Tweak/RCLocationTriggers.m).
@interface RCLocationTriggerViewController : UITableViewController
- (instancetype)initWithTriggerKey:(NSString *)triggerKey;
// "Arrive at Home" / "Leave Home"
+ (NSString *)nameForArriving:(BOOL)arriving place:(NSString *)place;
@end
