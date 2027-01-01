#import "RCTriggerCatalog.h"

// Multi-finger gestures: one key per (kind, finger count). Two fingers keep the names they have
// had since the gesture was added; 3 through 5 follow the same pattern. Nothing else in the app,
// the tweak or the Web UI spells one of these keys out.
static NSString *const kMultiFingerKeys[RCMultiFingerKindCount][4] = {
    { @"trigger_two_finger_tap", @"trigger_three_finger_tap", @"trigger_four_finger_tap", @"trigger_five_finger_tap" },
    { @"trigger_two_finger_swipe_left", @"trigger_three_finger_swipe_left", @"trigger_four_finger_swipe_left", @"trigger_five_finger_swipe_left" },
    { @"trigger_two_finger_swipe_right", @"trigger_three_finger_swipe_right", @"trigger_four_finger_swipe_right", @"trigger_five_finger_swipe_right" },
    { @"trigger_two_finger_swipe_up", @"trigger_three_finger_swipe_up", @"trigger_four_finger_swipe_up", @"trigger_five_finger_swipe_up" },
    { @"trigger_two_finger_swipe_down", @"trigger_three_finger_swipe_down", @"trigger_four_finger_swipe_down", @"trigger_five_finger_swipe_down" },
    { @"trigger_two_finger_rotate_cw", @"trigger_three_finger_rotate_cw", @"trigger_four_finger_rotate_cw", @"trigger_five_finger_rotate_cw" },
    { @"trigger_two_finger_rotate_ccw", @"trigger_three_finger_rotate_ccw", @"trigger_four_finger_rotate_ccw", @"trigger_five_finger_rotate_ccw" },
    { @"trigger_statusbar_two_finger_swipe_down", @"trigger_statusbar_three_finger_swipe_down", @"trigger_statusbar_four_finger_swipe_down", @"trigger_statusbar_five_finger_swipe_down" },
    { @"trigger_bottom_two_finger_swipe_up", @"trigger_bottom_three_finger_swipe_up", @"trigger_bottom_four_finger_swipe_up", @"trigger_bottom_five_finger_swipe_up" },
};

// The words each kind is called: '3-Finger ' + this in a name, 'Finger ' + this in a label
static NSString *const kMultiFingerKindTitles[RCMultiFingerKindCount] = {
    @"Tap",
    @"Swipe Left",
    @"Swipe Right",
    @"Swipe Up",
    @"Swipe Down",
    @"Rotate Clockwise",
    @"Rotate Counter-Clockwise",
    @"Top Slide Down",
    @"Bottom Slide Up",
};

static BOOL RCIndexForKey(NSString *key, RCMultiFingerKind *outKind, NSInteger *outFingers) {
    if (![key isKindOfClass:[NSString class]]) return NO;
    for (NSInteger kind = 0; kind < RCMultiFingerKindCount; kind++) {
        for (NSInteger i = 0; i < 4; i++) {
            if ([key isEqualToString:kMultiFingerKeys[kind][i]]) {
                if (outKind) *outKind = (RCMultiFingerKind)kind;
                if (outFingers) *outFingers = RCMultiFingerCountMin + i;
                return YES;
            }
        }
    }
    return NO;
}

NSString *RCMultiFingerKey(RCMultiFingerKind kind, NSInteger fingers) {
    if (kind < 0 || kind >= RCMultiFingerKindCount) return nil;
    if (fingers < RCMultiFingerCountMin || fingers > RCMultiFingerCountMax) return nil;
    return kMultiFingerKeys[kind][fingers - RCMultiFingerCountMin];
}

BOOL RCMultiFingerParseKey(NSString *key, RCMultiFingerKind *kind, NSInteger *fingers) {
    return RCIndexForKey(key, kind, fingers);
}

NSString *RCMultiFingerTitle(RCMultiFingerKind kind, NSInteger fingers) {
    if (kind < 0 || kind >= RCMultiFingerKindCount) return nil;
    if (fingers < RCMultiFingerCountMin || fingers > RCMultiFingerCountMax) return nil;
    return [NSString stringWithFormat:@"%ld-Finger %@", (long)fingers, kMultiFingerKindTitles[kind]];
}

// "Finger Tap", "Finger Swipe Up": the gesture itself, without a count, for the New Trigger menu.
// The count is chosen when it is added, then changed from the trigger's More menu (Fingers)
NSString *RCMultiFingerLabel(RCMultiFingerKind kind) {
    if (kind < 0 || kind >= RCMultiFingerKindCount) return nil;
    return [NSString stringWithFormat:@"Finger %@", kMultiFingerKindTitles[kind]];
}

BOOL RCMultiFingerKindIsBarSlide(RCMultiFingerKind kind) {
    return kind == RCMultiFingerKindTopSlideDown || kind == RCMultiFingerKindBottomSlideUp;
}

NSArray<NSString *> *RCMultiFingerKeysForCount(NSInteger fingers) {
    if (fingers < RCMultiFingerCountMin || fingers > RCMultiFingerCountMax) return @[];
    NSMutableArray *keys = [NSMutableArray array];
    for (NSInteger kind = 0; kind < RCMultiFingerKindCount; kind++) {
        [keys addObject:kMultiFingerKeys[kind][fingers - RCMultiFingerCountMin]];
    }
    return keys;
}

NSArray<NSString *> *RCMultiFingerAllKeys(void) {
    static NSArray *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray *all = [NSMutableArray array];
        for (NSInteger fingers = RCMultiFingerCountMin; fingers <= RCMultiFingerCountMax; fingers++) {
            [all addObjectsFromArray:RCMultiFingerKeysForCount(fingers)];
        }
        keys = [all copy];
    });
    return keys;
}

// Status bar and bottom bar gestures: one key per (gesture, position), Anywhere first; empty where
// there is none. The zones are RC_ZoneForProgress in the tweak, which runs a part's own trigger before
// Anywhere.
static NSString *const kBarKeys[RCBarKindCount][4] = {
    { @"", @"trigger_statusbar_left_tap", @"trigger_statusbar_center_tap", @"trigger_statusbar_right_tap" },
    { @"trigger_statusbar_double_tap", @"trigger_statusbar_left_double_tap", @"trigger_statusbar_center_double_tap", @"trigger_statusbar_right_double_tap" },
    { @"", @"trigger_statusbar_left_hold", @"trigger_statusbar_center_hold", @"trigger_statusbar_right_hold" },
    { @"trigger_statusbar_swipe_left", @"trigger_statusbar_left_swipe_left", @"trigger_statusbar_center_swipe_left", @"trigger_statusbar_right_swipe_left" },
    { @"trigger_statusbar_swipe_right", @"trigger_statusbar_left_swipe_right", @"trigger_statusbar_center_swipe_right", @"trigger_statusbar_right_swipe_right" },
    { @"", @"trigger_statusbar_swipe_down_left", @"trigger_statusbar_swipe_down_center", @"trigger_statusbar_swipe_down_right" },
    { @"", @"trigger_bottom_swipe_up_left", @"trigger_bottom_swipe_up_center", @"trigger_bottom_swipe_up_right" },
    { @"", @"trigger_bottom_swipe_down_left", @"trigger_bottom_swipe_down_center", @"trigger_bottom_swipe_down_right" },
};

static NSString *const kBarKindTitles[RCBarKindCount] = {
    @"Status Bar Tap",
    @"Status Bar Double Tap",
    @"Status Bar Hold",
    @"Status Bar Swipe Left",
    @"Status Bar Swipe Right",
    @"Top Swipe Down",
    @"Bottom Swipe Up",
    @"Bottom Swipe Down",
};

static NSString *const kBarPositionTitles[RCBarPositionCount] = {
    @"Anywhere",
    @"Left",
    @"Center",
    @"Right",
};

NSString *RCBarKey(RCBarKind kind, RCBarPosition position) {
    if (kind < 0 || kind >= RCBarKindCount || position < 0 || position >= RCBarPositionCount) return nil;
    NSString *key = kBarKeys[kind][position];
    return key.length ? key : nil;
}

BOOL RCBarParseKey(NSString *key, RCBarKind *outKind, RCBarPosition *outPosition) {
    if (![key isKindOfClass:[NSString class]] || !key.length) return NO;
    for (NSInteger kind = 0; kind < RCBarKindCount; kind++) {
        for (NSInteger position = 0; position < RCBarPositionCount; position++) {
            if (![key isEqualToString:kBarKeys[kind][position]]) continue;
            if (outKind) *outKind = (RCBarKind)kind;
            if (outPosition) *outPosition = (RCBarPosition)position;
            return YES;
        }
    }
    return NO;
}

NSString *RCBarLabel(RCBarKind kind) {
    return kind >= 0 && kind < RCBarKindCount ? kBarKindTitles[kind] : nil;
}

NSString *RCBarPositionTitle(RCBarPosition position) {
    return position >= 0 && position < RCBarPositionCount ? kBarPositionTitles[position] : nil;
}

NSArray<NSString *> *RCBarKeysForKind(RCBarKind kind) {
    NSMutableArray *keys = [NSMutableArray array];
    for (NSInteger position = 0; position < RCBarPositionCount; position++) {
        NSString *key = RCBarKey(kind, (RCBarPosition)position);
        if (key) [keys addObject:key];
    }
    return keys;
}

NSString *RCBarName(RCBarKind kind) {
    return kind == RCBarKindBottomSwipeUp || kind == RCBarKindBottomSwipeDown ? @"Bottom Bar" : @"Status Bar";
}

NSArray<NSString *> *RCTriggerVariantKeys(NSString *key) {
    RCMultiFingerKind kind;
    if (RCMultiFingerParseKey(key, &kind, NULL)) {
        NSMutableArray *keys = [NSMutableArray array];
        for (NSInteger n = RCMultiFingerCountMin; n <= RCMultiFingerCountMax; n++) [keys addObject:RCMultiFingerKey(kind, n)];
        return keys;
    }
    RCBarKind barKind;
    return RCBarParseKey(key, &barKind, NULL) ? RCBarKeysForKind(barKind) : nil;
}

NSString *RCTriggerVariantTitle(NSString *key) {
    NSInteger fingers = 0;
    if (RCMultiFingerParseKey(key, NULL, &fingers)) return [NSString stringWithFormat:@"%ld Fingers", (long)fingers];
    RCBarPosition position;
    return RCBarParseKey(key, NULL, &position) ? RCBarPositionTitle(position) : nil;
}

// The name a built-in trigger has. Two-finger (and 3, 4 and 5) gestures are named from their kind
// and count, so adding a count never means adding nine names here.
static NSDictionary<NSString *, NSString *> *RCBuiltInTitles(void) {
    static NSDictionary *titles;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        titles = @{
            @"shake": @"Shake Device",
            @"trigger_device_lock": @"Device Locked",
            @"trigger_device_unlock": @"Device Unlocked",
            @"trigger_device_lock_screen_shown": @"Lock Screen Shown",
            @"trigger_power_connect": @"Power Connected",
            @"trigger_power_disconnect": @"Power Disconnected",
            @"trigger_device_airplane_on": @"Airplane Mode On",
            @"trigger_device_airplane_off": @"Airplane Mode Off",
            @"trigger_device_camera_on": @"Camera Started",
            @"trigger_device_camera_off": @"Camera Stopped",
            @"trigger_device_findmy_sound": @"Find My Sound",
            @"trigger_carplay_connect": @"CarPlay Connected",
            @"trigger_carplay_disconnect": @"CarPlay Disconnected",
            @"trigger_device_rotated_landscape": @"Rotated to Landscape",
            @"trigger_device_rotated_portrait": @"Rotated to Portrait",
            @"trigger_device_orientation_portrait_up": @"Portrait Up",
            @"trigger_device_orientation_landscape_left": @"Landscape Left",
            @"trigger_device_orientation_landscape_right": @"Landscape Right",
            @"trigger_device_orientation_portrait_upside_down": @"Portrait Upside Down",
            @"trigger_media_play": @"Media Playing",
            @"trigger_media_pause": @"Media Paused",
            @"trigger_media_track_change": @"Media Track Changed",
            @"trigger_device_call_incoming": @"Incoming Call",
            @"trigger_device_call_start": @"Call Started",
            @"trigger_device_call_end": @"Call Ended",
            @"trigger_sequence_edited": @"Action Sequence Edited",
            @"volume_up_hold": @"Volume Up Hold",
            @"volume_down_hold": @"Volume Down Hold",
            @"volume_both_press": @"Volume Up + Down (Both)",
            @"volume_up_then_down": @"Volume Up then Down",
            @"volume_down_then_up": @"Volume Down then Up",
            @"power_double_tap": @"Power Double-Tap",
            @"power_long_press": @"Power Long Press",
            @"power_triple_click": @"Power Triple Click",
            @"power_quadruple_click": @"Power Quadruple Click",
            @"power_volume_up": @"Power + Volume Up",
            @"power_volume_down": @"Power + Volume Down",
            @"trigger_statusbar_left_hold": @"Status Bar Left Hold",
            @"trigger_statusbar_center_hold": @"Status Bar Center Hold",
            @"trigger_statusbar_right_hold": @"Status Bar Right Hold",
            @"trigger_statusbar_swipe_left": @"Status Bar Swipe Left",
            @"trigger_statusbar_swipe_right": @"Status Bar Swipe Right",
            @"trigger_statusbar_double_tap": @"Status Bar Double Tap",
            @"trigger_statusbar_left_tap": @"Status Bar Tap (Left)",
            @"trigger_statusbar_center_tap": @"Status Bar Tap (Center)",
            @"trigger_statusbar_right_tap": @"Status Bar Tap (Right)",
            @"trigger_statusbar_left_double_tap": @"Status Bar Double Tap (Left)",
            @"trigger_statusbar_center_double_tap": @"Status Bar Double Tap (Center)",
            @"trigger_statusbar_right_double_tap": @"Status Bar Double Tap (Right)",
            @"trigger_statusbar_left_swipe_left": @"Status Bar Swipe Left (Left)",
            @"trigger_statusbar_left_swipe_right": @"Status Bar Swipe Right (Left)",
            @"trigger_statusbar_center_swipe_left": @"Status Bar Swipe Left (Center)",
            @"trigger_statusbar_center_swipe_right": @"Status Bar Swipe Right (Center)",
            @"trigger_statusbar_right_swipe_left": @"Status Bar Swipe Left (Right)",
            @"trigger_statusbar_right_swipe_right": @"Status Bar Swipe Right (Right)",
            @"trigger_statusbar_swipe_down_left": @"Top Swipe Down (Left)",
            @"trigger_statusbar_swipe_down_center": @"Top Swipe Down (Center)",
            @"trigger_statusbar_swipe_down_right": @"Top Swipe Down (Right)",
            @"trigger_home_triple_click": @"Home Button (Triple Click)",
            @"trigger_home_quadruple_click": @"Home Button (Quadruple Click)",
            @"trigger_home_hold": @"Home Button (Hold)",
            @"trigger_home_power": @"Home + Power",
            @"trigger_home_double_click": @"Home Button (Double Click)",
            @"touchid_hold": @"Touch ID Hold (Rest Finger)",
            @"touchid_tap": @"Touch ID Single Tap",
            @"trigger_edge_left_swipe_up": @"Left Edge Swipe Up",
            @"trigger_edge_left_swipe_down": @"Left Edge Swipe Down",
            @"trigger_edge_right_swipe_up": @"Right Edge Swipe Up",
            @"trigger_edge_right_swipe_down": @"Right Edge Swipe Down",
            @"trigger_ringer_mute": @"Ringer Muted (Silent Mode On)",
            @"trigger_ringer_unmute": @"Ringer Unmuted (Silent Mode Off)",
            @"trigger_ringer_toggle": @"Ringer Toggled (Any Change)",
            @"trigger_watch_ping": @"Ping iPhone",
            @"trigger_watch_ping_hold": @"Ping iPhone (Hold)",
            @"trigger_watch_connect": @"Watch Connected",
            @"trigger_watch_disconnect": @"Watch Disconnected",
            @"trigger_watch_charging_start": @"Watch Started Charging",
            @"trigger_watch_charging_stop": @"Watch Stopped Charging",
            @"trigger_watch_face": @"Watch Face: Any",
            @"trigger_bottombar_swipe_left": @"Bottom Bar Swipe Left",
            @"trigger_bottombar_swipe_right": @"Bottom Bar Swipe Right",
            @"trigger_bottom_swipe_up_left": @"Bottom Swipe Up (Left)",
            @"trigger_bottom_swipe_up_center": @"Bottom Swipe Up (Center)",
            @"trigger_bottom_swipe_up_right": @"Bottom Swipe Up (Right)",
            @"trigger_bottom_swipe_down_left": @"Bottom Swipe Down (Left)",
            @"trigger_bottom_swipe_down_center": @"Bottom Swipe Down (Center)",
            @"trigger_bottom_swipe_down_right": @"Bottom Swipe Down (Right)",
        };
    });
    return titles;
}

// The keys each fixed section lists, in the order its screen shows them.
static NSDictionary<NSString *, NSArray<NSString *> *> *RCSectionKeys(void) {
    static NSDictionary *sections;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sections = @{
            @"Volume Buttons": @[@"volume_up_hold", @"volume_down_hold", @"volume_both_press", @"volume_up_then_down", @"volume_down_then_up"],
            @"Power Button": @[@"power_double_tap", @"power_triple_click", @"power_quadruple_click", @"power_volume_up", @"power_volume_down", @"power_long_press"],
            @"Status Bar": @[@"trigger_statusbar_left_hold", @"trigger_statusbar_center_hold", @"trigger_statusbar_right_hold",
                             @"trigger_statusbar_swipe_left", @"trigger_statusbar_swipe_right", @"trigger_statusbar_double_tap",
                             @"trigger_statusbar_left_tap", @"trigger_statusbar_center_tap", @"trigger_statusbar_right_tap",
                             @"trigger_statusbar_left_double_tap", @"trigger_statusbar_center_double_tap", @"trigger_statusbar_right_double_tap",
                             @"trigger_statusbar_left_swipe_left", @"trigger_statusbar_left_swipe_right",
                             @"trigger_statusbar_center_swipe_left", @"trigger_statusbar_center_swipe_right",
                             @"trigger_statusbar_right_swipe_left", @"trigger_statusbar_right_swipe_right",
                             @"trigger_statusbar_swipe_down_left", @"trigger_statusbar_swipe_down_center", @"trigger_statusbar_swipe_down_right"],
            @"Edge Gestures": @[@"trigger_edge_left_swipe_up", @"trigger_edge_left_swipe_down", @"trigger_edge_right_swipe_up", @"trigger_edge_right_swipe_down"],
            @"Bottom Bar Gestures": @[@"trigger_bottombar_swipe_left", @"trigger_bottombar_swipe_right",
                                      @"trigger_bottom_swipe_up_left", @"trigger_bottom_swipe_up_center", @"trigger_bottom_swipe_up_right",
                                      @"trigger_bottom_swipe_down_left", @"trigger_bottom_swipe_down_center", @"trigger_bottom_swipe_down_right"],
            @"Multi-Finger Gestures": RCMultiFingerKeysForCount(RCMultiFingerCountMin), // the nine listed; every count is addable
            @"Home Button": @[@"trigger_home_double_click", @"trigger_home_triple_click", @"trigger_home_quadruple_click", @"trigger_home_hold", @"trigger_home_power", @"touchid_tap", @"touchid_hold"],
            @"Ringer Switch": @[@"trigger_ringer_mute", @"trigger_ringer_unmute", @"trigger_ringer_toggle"],
            @"Apple Watch": @[@"trigger_watch_ping", @"trigger_watch_ping_hold", @"trigger_watch_connect", @"trigger_watch_disconnect", @"trigger_watch_charging_start", @"trigger_watch_charging_stop", @"trigger_watch_face"],
            @"Physical Orientation": @[@"trigger_device_orientation_portrait_up", @"trigger_device_orientation_landscape_left", @"trigger_device_orientation_landscape_right", @"trigger_device_orientation_portrait_upside_down"],
            @"Motion Gestures": @[@"shake"],
            @"Configuration": @[@"trigger_sequence_edited"],
        };
    });
    return sections;
}

// The sections that collect whatever has been created, by each trigger key's prefix. Longest
// first where one starts another (mqtt_sub_ before mqtt_).
static NSArray<NSArray<NSString *> *> *RCPrefixSections(void) {
    static NSArray *sections;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sections = @[
            @[@"Apple Watch", @"trigger_watch_face_", @"trigger_watch_battery_"],
            @[@"Device State", @"trigger_device_focus_", @"trigger_device_battery_", @"trigger_device_", @"trigger_power_", @"trigger_media_", @"trigger_carplay_"],
            @[@"Control Center Buttons", @"trigger_cc_button_"],
            @[@"Widget Triggers", @"trigger_widget_button_"],
            @[@"NFC Tags", @"nfc_"],
            @[@"WiFi Network Triggers", @"wifi_"],
            @[@"Bluetooth Device Triggers", @"bt_"],
            @[@"Audio Output Triggers", @"output_"],
            @[@"Notifications", @"notiftap_", @"notifbtn_"],
            @[@"Notification Triggers", @"notify_", @"notif_"],
            @[@"App Launch Triggers", @"app_launch_"],
            @[@"App Exit Triggers", @"app_exit_"],
            @[@"App Long Press Triggers", @"app_hold_"],
            @[@"App Menu Item Triggers", @"app_menu_"],
            @[@"Location Triggers", @"loc_arrive_", @"loc_leave_"],
            @[@"Scheduled Triggers", @"sched_"],
            @[@"MQTT Subscription Triggers", @"mqtt_sub_", @"mqtt_"],
            @[@"Chained Triggers", @"chain_"],
            @[@"Add-on Triggers", @"addon_"],
        ];
    });
    return sections;
}

NSArray<NSString *> *RCTriggerSectionTitles(void) {
    static NSArray *titles;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray *list = [NSMutableArray array];
        for (NSString *title in @[@"Volume Buttons", @"Power Button", @"Status Bar", @"Edge Gestures", @"Bottom Bar Gestures",
                                  @"Multi-Finger Gestures", @"Home Button", @"Ringer Switch", @"Apple Watch",
                                  @"Physical Orientation", @"Device State", @"Motion Gestures", @"Control Center Buttons", @"Widget Triggers",
                                  @"NFC Tags", @"WiFi Network Triggers", @"Bluetooth Device Triggers", @"Audio Output Triggers",
                                  @"Notifications", @"Notification Triggers", @"App Launch Triggers", @"App Exit Triggers",
                                  @"App Long Press Triggers", @"App Menu Item Triggers", @"Location Triggers", @"Scheduled Triggers",
                                  @"MQTT Subscription Triggers", @"Chained Triggers", @"Add-on Triggers", @"Configuration"]) {
            [list addObject:title];
        }
        titles = [list copy];
    });
    return titles;
}

NSArray<NSString *> *RCTriggerKeysForSection(NSString *section) {
    NSArray *keys = RCSectionKeys()[section ?: @""];
    return keys ?: @[];
}

NSString *RCTriggerSectionForKey(NSString *key) {
    if (![key isKindOfClass:[NSString class]] || !key.length) return @"Other";
    for (NSString *section in RCSectionKeys()) {
        if ([RCSectionKeys()[section] containsObject:key]) return section;
    }
    for (NSArray<NSString *> *entry in RCPrefixSections()) {
        for (NSUInteger i = 1; i < entry.count; i++) {
            if ([key hasPrefix:entry[i]]) return entry[0];
        }
    }
    return @"Other";
}

// The label a built-in trigger is listed under: a multi-finger gesture reads as its label
// ("Finger Tap"), the rest as their name
NSString *RCTriggerBuiltInLabel(NSString *key) {
    RCMultiFingerKind kind;
    NSInteger fingers = 0;
    if (RCIndexForKey(key, &kind, &fingers)) return RCMultiFingerLabel(kind);
    return RCTriggerBuiltInTitle(key);
}

NSString *RCTriggerBuiltInTitle(NSString *key) {
    RCMultiFingerKind kind;
    NSInteger fingers = 0;
    if (RCIndexForKey(key, &kind, &fingers)) return RCMultiFingerTitle(kind, fingers);
    return RCBuiltInTitles()[key ?: @""];
}

NSArray<NSString *> *RCTriggerBuiltInKeys(void) {
    static NSArray *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray *all = [RCBuiltInTitles().allKeys mutableCopy];
        [all addObjectsFromArray:RCMultiFingerAllKeys()];
        keys = [all sortedArrayUsingSelector:@selector(compare:)];
    });
    return keys;
}

NSArray<NSString *> *RCTriggerCreatedPrefixes(void) {
    static NSArray *prefixes;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray *all = [NSMutableArray array];
        for (NSArray<NSString *> *entry in RCPrefixSections()) {
            for (NSUInteger i = 1; i < entry.count; i++) [all addObject:entry[i]];
        }
        [all sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
            if (a.length != b.length) return a.length > b.length ? NSOrderedAscending : NSOrderedDescending;
            return [a compare:b];
        }];
        prefixes = [all copy];
    });
    return prefixes;
}

// The names a chain step and the pause use have always been the buttons and the screen gestures.
// Both read the same lists here, so a new gesture is in or out of both on purpose.
static NSArray<NSString *> *RCGestureTriggerPrefixes(void) {
    return @[@"volume_", @"power_", @"trigger_statusbar_", @"trigger_edge_", @"trigger_bottombar_",
             @"trigger_bottom_swipe_", @"trigger_home_", @"touchid_", @"trigger_ringer_", @"nfc_"];
}

static BOOL RCKeyIsMultiFinger(NSString *key) {
    RCMultiFingerKind kind;
    NSInteger fingers = 0;
    return RCMultiFingerParseKey(key, &kind, &fingers);
}

BOOL RCTriggerCanBeChainStep(NSString *key) {
    if (![key isKindOfClass:[NSString class]] || [key hasPrefix:@"chain_"]) return NO;
    for (NSString *prefix in RCGestureTriggerPrefixes()) {
        if ([key hasPrefix:prefix]) return YES;
    }
    if (RCKeyIsMultiFinger(key)) return YES;
    if ([key hasPrefix:@"trigger_cc_button_"]) return YES;
    if ([key hasPrefix:@"trigger_widget_button_"]) return YES;
    return [@[@"shake", @"trigger_watch_ping", @"trigger_watch_ping_hold"] containsObject:key];
}

BOOL RCTriggerStopsOnPause(NSString *key) {
    if (![key isKindOfClass:[NSString class]] || [key hasPrefix:@"chain_"]) return NO;
    if ([key isEqualToString:@"shake"]) return YES;
    // NFC tags can be chain steps but are never paused: the pause is for buttons and gestures, and a tweak
    // that pauses those may be waiting for a tag
    if ([key hasPrefix:@"nfc_"]) return NO;
    for (NSString *prefix in RCGestureTriggerPrefixes()) {
        if ([key hasPrefix:prefix]) return YES;
    }
    return RCKeyIsMultiFinger(key);
}

BOOL RCTriggerFreezesScroll(NSString *key) {
    if (RCKeyIsMultiFinger(key)) {
        RCMultiFingerKind kind;
        NSInteger fingers = 0;
        RCMultiFingerParseKey(key, &kind, &fingers);
        return RCMultiFingerKindIsBarSlide(kind);
    }
    return [key hasPrefix:@"trigger_statusbar_"] || [key hasPrefix:@"trigger_edge_"] ||
           [key hasPrefix:@"trigger_bottombar_"] || [key hasPrefix:@"trigger_bottom_swipe_"];
}

BOOL RCTriggerCanRename(NSString *key) {
    if (![key isKindOfClass:[NSString class]]) return NO;
    // Long-press triggers inherit their paired Control Center button's name
    if ([key hasPrefix:@"trigger_cc_button_hold_"]) return NO;
    for (NSString *prefix in RCTriggerCreatedPrefixes()) {
        if ([key hasPrefix:prefix]) return YES;
    }
    return NO;
}

NSString *const RCRuleKeyPrefix = @"rule_";
NSString *const RCRuleWhenKey = @"ruleWhen";
NSString *const RCRuleConditionsKey = @"ruleConditions";
NSString *const RCRuleModeKey = @"ruleMode";
NSString *const RCRuleModeInstead = @"instead";
NSString *const RCRuleModeAdd = @"add";
NSString *const RCRuleEventMatchKey = @"ruleEventMatch";

NSString *const RCRuleEventCLICommandKey = @"event_cli_command";
NSString *const RCRuleEventLogEntryKey = @"event_log_entry";

NSArray<NSString *> *RCRuleEventKeys(void) {
    return @[RCRuleEventCLICommandKey, RCRuleEventLogEntryKey];
}

BOOL RCRuleIsEventKey(NSString *key) {
    return [key isKindOfClass:[NSString class]] && ([key isEqualToString:RCRuleEventCLICommandKey] || [key isEqualToString:RCRuleEventLogEntryKey]);
}

NSString *RCRuleEventTitleForKey(NSString *key) {
    if ([key isEqualToString:RCRuleEventCLICommandKey]) return @"Command";
    if ([key isEqualToString:RCRuleEventLogEntryKey]) return @"Log Entry";
    return nil;
}

NSString *RCRuleEventMatchLabelForKey(NSString *key) {
    if ([key isEqualToString:RCRuleEventCLICommandKey]) return @"Command Contains";
    if ([key isEqualToString:RCRuleEventLogEntryKey]) return @"Log Text Contains";
    return @"Match";
}

NSString *RCRuleEventDetailForKey(NSString *key) {
    if ([key isEqualToString:RCRuleEventCLICommandKey]) return @"Any command, however it was run";
    if ([key isEqualToString:RCRuleEventLogEntryKey]) return @"Any new line in the live log";
    return nil;
}

BOOL RCTriggerIsRuleKey(NSString *key) {
    return [key isKindOfClass:[NSString class]] && [key hasPrefix:RCRuleKeyPrefix];
}
