// Location triggers: arriving at or leaving a place.
//
// loc_arrive_<id> / loc_leave_<id> keep their place in the trigger's own data:
//   place = { name, latitude, longitude, radius (meters) }
// SpringBoard watches each one as a region in RemoteCompanion's name (an "effective bundle"
// location manager, which SpringBoard is entitled to make), so the triggers work with the app
// closed and use the app's own Location permission (Always). locationd wakes SpringBoard on a
// crossing; nothing here polls, keeps GPS running or asks where the phone is.
#import <CoreLocation/CoreLocation.h>
#import <Foundation/Foundation.h>
#import "RCLocationTriggers.h"

void RCExecuteTrigger(NSString *triggerKey);
void SRLogMin(NSString *format, ...);

static NSString *const kRCAppBundleId = @"com.saihgupr.remotecompanion";
static NSString *const kRCArrivePrefix = @"loc_arrive_";
static NSString *const kRCLeavePrefix = @"loc_leave_";

@interface CLLocationManager (RCEffectiveBundle)
- (instancetype)initWithEffectiveBundleIdentifier:(NSString *)bundleIdentifier;
+ (CLAuthorizationStatus)authorizationStatusForBundleIdentifier:(NSString *)bundleIdentifier;
@end

@interface RCLocationWatcher : NSObject <CLLocationManagerDelegate>
@property (nonatomic, strong) CLLocationManager *manager;
// What each region was last seen as on a crossing (inside or outside), for status
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *states;
@property (nonatomic, copy) NSDictionary<NSString *, CLCircularRegion *> *wanted;
@end

static RCLocationWatcher *g_rcLocationWatcher = nil;

BOOL RCIsLocationTriggerKey(NSString *key) {
    return [key hasPrefix:kRCArrivePrefix] || [key hasPrefix:kRCLeavePrefix];
}

static CLCircularRegion *RCRegionForTrigger(NSString *key, NSDictionary *data) {
    if (![data isKindOfClass:[NSDictionary class]]) return nil;
    if ([data[@"enabled"] respondsToSelector:@selector(boolValue)] && ![data[@"enabled"] boolValue]) return nil;
    NSDictionary *place = data[@"place"];
    if (![place isKindOfClass:[NSDictionary class]]) return nil;
    CLLocationDegrees latitude = [place[@"latitude"] doubleValue], longitude = [place[@"longitude"] doubleValue];
    CLLocationCoordinate2D center = CLLocationCoordinate2DMake(latitude, longitude);
    if (!CLLocationCoordinate2DIsValid(center) || (latitude == 0 && longitude == 0)) return nil;
    // iOS doesn't tell a crossing apart well below about 100 m, and watches no wider than it says
    static CLLocationDistance most;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        most = [CLLocationManager new].maximumRegionMonitoringDistance; // read once: it doesn't change
        if (most <= 100) most = 400000;
    });
    CLLocationDistance radius = MAX(100, MIN(most, [place[@"radius"] doubleValue] ?: 200));
    CLCircularRegion *region = [[CLCircularRegion alloc] initWithCenter:center radius:radius identifier:key];
    BOOL arrive = [key hasPrefix:kRCArrivePrefix];
    region.notifyOnEntry = arrive;
    region.notifyOnExit = !arrive;
    return region;
}

static NSString *RCAuthorizationName(CLAuthorizationStatus status) {
    switch (status) {
        case kCLAuthorizationStatusAuthorizedAlways: return @"always";
        case kCLAuthorizationStatusAuthorizedWhenInUse: return @"while using";
        case kCLAuthorizationStatusDenied: return @"denied";
        case kCLAuthorizationStatusRestricted: return @"restricted";
        default: return @"not asked";
    }
}

static CLAuthorizationStatus RCAppAuthorization(void) {
    if ([CLLocationManager respondsToSelector:@selector(authorizationStatusForBundleIdentifier:)]) {
        return [CLLocationManager authorizationStatusForBundleIdentifier:kRCAppBundleId];
    }
    return kCLAuthorizationStatusNotDetermined;
}

@implementation RCLocationWatcher

- (instancetype)init {
    if ((self = [super init])) {
        _states = [NSMutableDictionary dictionary];
        _wanted = @{};
    }
    return self;
}

- (CLLocationManager *)managerIfAvailable {
    if (self.manager) return self.manager;
    if (![CLLocationManager instancesRespondToSelector:@selector(initWithEffectiveBundleIdentifier:)]) {
        SRLogMin(@"📍 [RCLocation] This iOS has no effective-bundle location manager");
        return nil;
    }
    self.manager = [[CLLocationManager alloc] initWithEffectiveBundleIdentifier:kRCAppBundleId];
    self.manager.delegate = self;
    return self.manager;
}

- (void)syncWithTriggers:(NSDictionary *)triggers {
    NSMutableDictionary *wanted = [NSMutableDictionary dictionary];
    if ([triggers isKindOfClass:[NSDictionary class]]) {
        for (NSString *key in triggers) {
            if (!RCIsLocationTriggerKey(key)) continue;
            CLCircularRegion *region = RCRegionForTrigger(key, triggers[key]);
            if (region) wanted[key] = region;
        }
    }
    self.wanted = wanted;
    // Nothing to watch and nothing watched: no manager at all
    if (!wanted.count && !self.manager) return;
    CLLocationManager *manager = [self managerIfAvailable];
    if (!manager) return;

    // Regions this manager watches that no trigger wants any more (deleted, moved, switched off)
    for (CLRegion *region in [manager.monitoredRegions copy]) {
        if (![region isKindOfClass:[CLCircularRegion class]]) continue;
        CLCircularRegion *want = wanted[region.identifier];
        CLCircularRegion *have = (CLCircularRegion *)region;
        BOOL same = want && fabs(want.center.latitude - have.center.latitude) < 1e-7 && fabs(want.center.longitude - have.center.longitude) < 1e-7
                    && fabs(want.radius - have.radius) < 0.5 && want.notifyOnEntry == have.notifyOnEntry && want.notifyOnExit == have.notifyOnExit;
        if (same) continue;
        [manager stopMonitoringForRegion:region];
        [self.states removeObjectForKey:region.identifier];
    }
    NSSet *watching = [manager.monitoredRegions valueForKey:@"identifier"];
    for (NSString *key in wanted) {
        if ([watching containsObject:key]) continue;
        [manager startMonitoringForRegion:wanted[key]];
    }
    if (wanted.count) {
        SRLogMin(@"📍 [RCLocation] Watching %lu place(s); Location for RemoteCompanion: %@", (unsigned long)wanted.count, RCAuthorizationName(RCAppAuthorization()));
    }
}

- (void)locationManager:(CLLocationManager *)manager didDetermineState:(CLRegionState)state forRegion:(CLRegion *)region {
    self.states[region.identifier] = state == CLRegionStateInside ? @"inside" : state == CLRegionStateOutside ? @"outside" : @"unknown";
}

- (void)locationManager:(CLLocationManager *)manager didEnterRegion:(CLRegion *)region {
    self.states[region.identifier] = @"inside";
    if (![region.identifier hasPrefix:kRCArrivePrefix] || !self.wanted[region.identifier]) return;
    SRLogMin(@"📍 [RCLocation] Arrived: %@", region.identifier);
    RCExecuteTrigger(region.identifier);
}

- (void)locationManager:(CLLocationManager *)manager didExitRegion:(CLRegion *)region {
    self.states[region.identifier] = @"outside";
    if (![region.identifier hasPrefix:kRCLeavePrefix] || !self.wanted[region.identifier]) return;
    SRLogMin(@"📍 [RCLocation] Left: %@", region.identifier);
    RCExecuteTrigger(region.identifier);
}

- (void)locationManager:(CLLocationManager *)manager monitoringDidFailForRegion:(CLRegion *)region withError:(NSError *)error {
    SRLogMin(@"📍 [RCLocation] Can't watch %@: %@", region.identifier, error.localizedDescription);
    if (region.identifier) self.states[region.identifier] = [@"failed: " stringByAppendingString:error.localizedDescription ?: @"?"];
}

- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error {
    SRLogMin(@"📍 [RCLocation] Location error: %@", error.localizedDescription);
}

- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager {
    // Permission given after the places were set up: start the ones not being watched yet
    NSSet *watching = [manager.monitoredRegions valueForKey:@"identifier"];
    for (NSString *key in self.wanted) {
        if (![watching containsObject:key]) [manager startMonitoringForRegion:self.wanted[key]];
    }
}

@end

void RCLocationTriggersConfigChanged(NSDictionary *triggers) {
    if (!g_rcLocationWatcher) g_rcLocationWatcher = [[RCLocationWatcher alloc] init];
    [g_rcLocationWatcher syncWithTriggers:triggers];
}

NSString *RCLocationTriggersStatus(void) {
    NSMutableString *out = [NSMutableString stringWithFormat:@"Location for RemoteCompanion: %@\n", RCAuthorizationName(RCAppAuthorization())];
    RCLocationWatcher *watcher = g_rcLocationWatcher;
    if (!watcher.wanted.count) {
        [out appendString:@"No places"];
        return out;
    }
    NSSet *watching = [watcher.manager.monitoredRegions valueForKey:@"identifier"];
    for (NSString *key in [watcher.wanted.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        CLCircularRegion *region = watcher.wanted[key];
        [out appendFormat:@"%@  %.5f,%.5f  %.0f m  %@  %@\n", key, region.center.latitude, region.center.longitude, region.radius,
                          [watching containsObject:key] ? @"watching" : @"not watching", watcher.states[key] ?: @"unknown"];
    }
    return [out stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
}
