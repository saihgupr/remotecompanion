#import "RCSettingsPages.h"

static NSDictionary *RCSettingsPage(NSString *name, NSString *page, NSString *path, NSString *icon) {
    return @{ @"name": name, @"page": page, @"path": path, @"icon": icon };
}

@implementation RCSettingsPages

+ (NSArray<NSArray *> *)sections {
    static NSArray *sections;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sections = @[
            @[ @"Connections", @[
                RCSettingsPage(@"Wi-Fi", @"wifi", @"WIFI", @"wifi"),
                RCSettingsPage(@"Bluetooth", @"bluetooth", @"Bluetooth", @"dot.radiowaves.left.and.right"),
                RCSettingsPage(@"Cellular", @"cellular", @"MOBILE_DATA_SETTINGS_ID", @"antenna.radiowaves.left.and.right"),
                RCSettingsPage(@"AirDrop", @"airdrop", @"General&path=AIRDROP_LINK", @"square.and.arrow.up"),
                RCSettingsPage(@"CarPlay", @"carplay", @"General&path=CARPLAY", @"car.fill"),
                RCSettingsPage(@"VPN & Device Management", @"vpn", @"General&path=ManagedConfigurationList", @"lock.shield.fill"),
            ] ],
            @[ @"Notifications & Sounds", @[
                RCSettingsPage(@"Notifications", @"notifications", @"NOTIFICATIONS_ID", @"bell.badge.fill"),
                RCSettingsPage(@"Sounds & Haptics", @"sounds", @"Sounds", @"speaker.wave.3.fill"),
                RCSettingsPage(@"Focus", @"focus", @"DO_NOT_DISTURB", @"moon.fill"),
                RCSettingsPage(@"Screen Time", @"screen time", @"SCREEN_TIME", @"hourglass"),
            ] ],
            @[ @"Display", @[
                RCSettingsPage(@"Display & Brightness", @"display", @"DISPLAY", @"sun.max.fill"),
                RCSettingsPage(@"Auto-Lock", @"auto-lock", @"DISPLAY&path=AUTOLOCK", @"lock.fill"),
                RCSettingsPage(@"Text Size", @"text size", @"DISPLAY&path=TEXT_SIZE", @"textformat.size"),
                RCSettingsPage(@"Home Screen", @"home screen", @"HOME_SCREEN", @"square.grid.2x2.fill"),
                RCSettingsPage(@"Wallpaper", @"wallpaper", @"Wallpaper", @"photo.fill"),
                RCSettingsPage(@"Control Center", @"control center", @"ControlCenter", @"switch.2"),
            ] ],
            @[ @"General", @[
                RCSettingsPage(@"General", @"general", @"General", @"gear"),
                RCSettingsPage(@"About", @"about", @"General&path=About", @"info.circle.fill"),
                RCSettingsPage(@"Software Update", @"software update", @"General&path=SOFTWARE_UPDATE_LINK", @"arrow.down.circle.fill"),
                RCSettingsPage(@"Storage", @"storage", @"General&path=STORAGE_MGMT", @"internaldrive.fill"),
                RCSettingsPage(@"Background App Refresh", @"background app refresh", @"General&path=AUTO_CONTENT_DOWNLOAD", @"arrow.clockwise.circle.fill"),
                RCSettingsPage(@"Keyboards", @"keyboards", @"General&path=Keyboard", @"keyboard"),
                RCSettingsPage(@"Date & Time", @"date and time", @"General&path=DATE_AND_TIME", @"clock.fill"),
                RCSettingsPage(@"Language & Region", @"language", @"General&path=INTERNATIONAL", @"globe"),
                RCSettingsPage(@"Transfer or Reset", @"reset", @"General&path=Reset", @"arrow.counterclockwise"),
            ] ],
            @[ @"Accessibility & Siri", @[
                RCSettingsPage(@"Accessibility", @"accessibility", @"ACCESSIBILITY", @"figure.stand"),
                RCSettingsPage(@"Touch", @"touch", @"ACCESSIBILITY&path=TOUCH_REACHABILITY_TITLE", @"hand.tap.fill"),
                RCSettingsPage(@"Siri", @"siri", @"SIRI", @"mic.fill"),
            ] ],
            @[ @"Security & Battery", @[
                RCSettingsPage(@"Passcode", @"passcode", @"PASSCODE", @"lock.rotation"),
                RCSettingsPage(@"Privacy", @"privacy", @"Privacy", @"hand.raised.fill"),
                RCSettingsPage(@"Location Services", @"location", @"Privacy&path=LOCATION", @"location.fill"),
                RCSettingsPage(@"Emergency SOS", @"emergency sos", @"EMERGENCY_SOS", @"staroflife.fill"),
                RCSettingsPage(@"Battery", @"battery", @"BATTERY_USAGE", @"battery.100"),
            ] ],
        ];
    });
    return sections;
}

+ (NSDictionary<NSString *, NSString *> *)pageNamed:(NSString *)name {
    NSString *wanted = [name stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"\"' \t\n"]];
    for (NSArray *section in [self sections]) {
        for (NSDictionary *page in section[1]) {
            if ([page[@"page"] caseInsensitiveCompare:wanted] == NSOrderedSame || [page[@"name"] caseInsensitiveCompare:wanted] == NSOrderedSame) return page;
        }
    }
    return nil;
}

+ (NSString *)pageNameInCommand:(NSString *)command {
    static NSString *const start = @"open settings ";
    if (command.length <= start.length || [command compare:start options:NSCaseInsensitiveSearch range:NSMakeRange(0, start.length)] != NSOrderedSame) return nil;
    return [command substringFromIndex:start.length];
}

@end
