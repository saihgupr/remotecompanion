#import "RCAppDelegate.h"
#import "RCDocumentsPaths.h"
#import "RCLocationTriggerViewController.h"
#import "RCWhatsNew.h"
#import "RCServerClient.h"
#import "RCTriggersViewController.h"
#import "RCTriggersSplitViewController.h"
#import "RCSettingsViewController.h"
#import "RCIntegrationsViewController.h"
#import "RCHASettingsViewController.h"
#import "RCKMSettingsViewController.h"
#import "RCMQTTSettingsViewController.h"
#import "RCSettingsPageViewController.h"
#import "RCExcludedAppsViewController.h"
#import "RCTestKitViewController.h"
#import "RCWebUIAccessViewController.h"
#import "RCWidgetsSettingsViewController.h"
#import "RCWidgetEditorViewController.h"
#import "RCWidgetStore.h"
#import "RCConfigManager.h"
#import "RCActionsViewController.h"
#import "RCAddOnsViewController.h"
#import "RCAddOnDetailViewController.h"
#import "RCScanViewController.h"
#import <notify.h>
#import <sys/stat.h>

#define RCLog(...) do { \
    NSString *msg__ = [NSString stringWithFormat:__VA_ARGS__]; \
    NSString *logPath__ = RCDocsWritePath(@"rclog.txt"); \
    NSFileHandle *fh__ = [NSFileHandle fileHandleForWritingAtPath:logPath__]; \
    if (!fh__) { \
        [@"" writeToFile:logPath__ atomically:YES encoding:NSUTF8StringEncoding error:nil]; \
        fh__ = [NSFileHandle fileHandleForWritingAtPath:logPath__]; \
    } \
    [fh__ seekToEndOfFile]; \
    NSString *line__ = [NSString stringWithFormat:@"%@\n", msg__]; \
    [fh__ writeData:[line__ dataUsingEncoding:NSUTF8StringEncoding]]; \
    [fh__ closeFile]; \
    NSLog(@"%@", msg__); \
} while(0)

// Keep verticalSizeClass Regular so UINavigationBar preserves large titles in landscape.
@interface RCLargeTitleNavigationController : UINavigationController
@end

@implementation RCLargeTitleNavigationController

- (UITraitCollection *)traitCollection {
    UITraitCollection *base = [super traitCollection];
    if (base.verticalSizeClass == UIUserInterfaceSizeClassCompact) {
        UITraitCollection *regularV = [UITraitCollection traitCollectionWithVerticalSizeClass:UIUserInterfaceSizeClassRegular];
        return [UITraitCollection traitCollectionWithTraitsFromCollections:@[base, regularV]];
    }
    return base;
}

@end

@implementation RCAppDelegate

- (void)applicationDidEnterBackground:(__unused UIApplication *)application {
    [RCWidgetStore registerAppIfListingChanged];
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [@"--- APP LAUNCH ---" writeToFile:RCDocsWritePath(@"rclog.txt") atomically:YES encoding:NSUTF8StringEncoding error:nil];
    RCLog(@"App launched! starting didFinishLaunchingWithOptions");
    
    // Notification actions post as this app; show them while it's open too
    [UNUserNotificationCenter currentNotificationCenter].delegate = self;
    // Ask at launch, not only in the action editor: `rc notify` and Notification
    // actions post from the tweak, so anyone who never opens that editor would
    // never be asked and iOS would drop every notification without a word.
    [RCAppDelegate requestNotificationPermission];

    @try {
        self.window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
        RCLog(@"Window created");
        
        RCTriggersViewController *triggersVC = [[RCTriggersViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        RCLog(@"RCTriggersViewController created");
        
        // The container owns the navigation: the list's navigation controller, and the pane
        // that appears beside it in landscape
        RCTriggersSplitViewController *root = [[RCTriggersSplitViewController alloc] initWithTriggersViewController:triggersVC];
        RCLog(@"Split view created");
        UINavigationController *nav = root.primaryNavigationController;
        
        self.window.rootViewController = root;
        [self.window makeKeyAndVisible];
        RCLog(@"makeKeyAndVisible done");
        // What's New (or the welcome, on a first install), once the Triggers screen is up
        NSURL *launchURL = launchOptions[UIApplicationLaunchOptionsURLKey];
        BOOL launchingForScan = [launchURL.scheme.lowercaseString isEqualToString:@"remotecompanion"] &&
            ([launchURL.host.lowercaseString isEqualToString:@"scan"] ||
             [launchURL.path.lowercaseString isEqualToString:@"/scan"]);
        if (!launchingForScan) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (nav.presentedViewController && [nav.presentedViewController isKindOfClass:[RCScanViewController class]]) return;
                [RCWhatsNew showIfNeededFrom:nav];
            });
        }
    } @catch (NSException *exception) {
        RCLog(@"CRASH: %@ - %@", exception.name, exception.reason);
    }
    
    return YES;
}

+ (void)requestNotificationPermission {
    UNUserNotificationCenter *center = [UNUserNotificationCenter currentNotificationCenter];
    [center getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *settings) {
        if (settings.authorizationStatus != UNAuthorizationStatusNotDetermined) return;
        [center requestAuthorizationWithOptions:(UNAuthorizationOptionAlert | UNAuthorizationOptionSound | UNAuthorizationOptionBadge)
                              completionHandler:^(BOOL granted, NSError *error) {
            RCLog(@"Notification permission: %d %@", granted, error);
        }];
    }];
}

// A tap or button press that reached RC: SpringBoard runs a notification's tap and button triggers
// itself and RC stays closed, so getting here means it didn't (no such trigger, a button that
// needed the passcode first, or an iOS version where SpringBoard's part isn't there). Run the
// trigger now; the tweak skips one that's off or empty.
- (void)userNotificationCenter:(UNUserNotificationCenter *)center
didReceiveNotificationResponse:(UNNotificationResponse *)response
         withCompletionHandler:(void (^)(void))completionHandler {
    id tap = response.notification.request.content.userInfo[@"rcTap"];
    NSString *key = nil;
    if ([response.actionIdentifier isEqualToString:UNNotificationDefaultActionIdentifier] && [tap isKindOfClass:[NSString class]] && [tap length]) {
        key = [@"notiftap_" stringByAppendingString:tap];
    } else if ([response.actionIdentifier hasPrefix:@"rcbtn-"] && response.actionIdentifier.length > 6) {
        // A long-press menu button (one that needed the phone unlocked comes here after the passcode)
        key = [@"notifbtn_" stringByAppendingString:[response.actionIdentifier substringFromIndex:6]];
    }
    if (!key) {
        completionHandler();
        return;
    }
    RCLog(@"Notification response reached the app: %@", key);
    RCServerClient *client = [RCServerClient sharedClient];
    NSString *trigger = [@"trigger " stringByAppendingString:key];
    void (^runTrigger)(void) = ^{
        // Done once the command is sent: a button press may have launched RC in the background
        [client executeCommand:trigger completion:^(__unused NSString *output, __unused NSError *error) {
            dispatch_async(dispatch_get_main_queue(), completionHandler);
        }];
    };
    if (![key hasPrefix:@"notifbtn_"]) {
        runTrigger();
        return;
    }
    // A button that needed the passcode: an action waiting on this notification takes its answer
    // now that the passcode was given
    NSString *confirm = [@"notify confirm " stringByAppendingString:response.notification.request.identifier ?: @""];
    [client executeCommand:confirm completion:^(__unused NSString *output, __unused NSError *error) { runTrigger(); }];
}

- (void)userNotificationCenter:(UNUserNotificationCenter *)center
       willPresentNotification:(UNNotification *)notification
         withCompletionHandler:(void (^)(UNNotificationPresentationOptions))completionHandler {
    completionHandler(UNNotificationPresentationOptionBanner | UNNotificationPresentationOptionList | UNNotificationPresentationOptionSound);
}

// Fallback if an RC Assistant quick action reaches the app instead of being intercepted by SpringBoard
- (void)application:(UIApplication *)application
performActionForShortcutItem:(UIApplicationShortcutItem *)shortcutItem
  completionHandler:(void (^)(BOOL))completionHandler {
    NSString *type = shortcutItem.type;
    if ([type isEqualToString:@"com.saihgupr.remotecompanion.assistant"] ||
        [type hasPrefix:@"com.saihgupr.remotecompanion.assistant."]) {
        NSString *cmd = [type hasSuffix:@".type"] ? @"assistant type"
            : ([type hasSuffix:@".chat"] ? @"assistant chat" : @"assistant talk");
        [[RCServerClient sharedClient] executeCommand:cmd completion:^(__unused NSString *out, __unused NSError *err) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completionHandler) completionHandler(err == nil);
            });
        }];
        return;
    }
    if (completionHandler) completionHandler(NO);
}

- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary<UIApplicationOpenURLOptionsKey,id> *)options {
    RCLog(@"openURL received: %@", url);
    if (!url || ![url.scheme.lowercaseString isEqualToString:@"remotecompanion"]) {
        return NO;
    }
    
    NSString *host = url.host.lowercaseString ?: @"";
    NSString *path = url.path.lowercaseString ?: @"";
    
    // Support remotecompanion://settings, remotecompanion://nav/settings, remotecompanion:///settings
    NSString *destination = host;
    if ([host isEqualToString:@"widget"] && [path isEqualToString:@"/run"]) {
        destination = @"widget-run";
    }
    if ([host isEqualToString:@"nav"] || host.length == 0) {
        if ([path hasPrefix:@"/"]) {
            destination = [path substringFromIndex:1];
        } else {
            destination = path;
        }
    }
    
    NSURLComponents *components = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    NSMutableDictionary *queryParams = [NSMutableDictionary dictionary];
    for (NSURLQueryItem *item in components.queryItems) {
        if (item.name && item.value) {
            queryParams[item.name.lowercaseString] = item.value;
        }
    }
    
    dispatch_async(dispatch_get_main_queue(), ^{
        [self handleNavigationToDestination:destination queryParams:queryParams];
    });
    
    return YES;
}

- (void)handleNavigationToDestination:(NSString *)destination queryParams:(NSDictionary *)queryParams {
    // The window's root is the split container; routes pop, present and push through the list's
    // navigation controller (a plain nav root is still accepted)
    UIViewController *root = self.window.rootViewController;
    UINavigationController *rootNav = nil;
    RCTriggersViewController *triggersVC = nil;
    if ([root isKindOfClass:[RCTriggersSplitViewController class]]) {
        RCTriggersSplitViewController *split = (RCTriggersSplitViewController *)root;
        rootNav = split.primaryNavigationController;
        triggersVC = split.triggersViewController;
    } else if ([root isKindOfClass:[UINavigationController class]]) {
        rootNav = (UINavigationController *)root;
        if ([rootNav.viewControllers.firstObject isKindOfClass:[RCTriggersViewController class]]) {
            triggersVC = (RCTriggersViewController *)rootNav.viewControllers.firstObject;
        }
    }
    if (!rootNav || !triggersVC) return;
    
    // Dismiss any presented modal on root
    if (rootNav.presentedViewController) {
        [rootNav dismissViewControllerAnimated:NO completion:nil];
    }
    [rootNav popToRootViewControllerAnimated:NO];
    
    if ([destination isEqualToString:@"home"] || [destination isEqualToString:@"triggers"] || destination.length == 0) {
        return;
    }
    
    if ([destination isEqualToString:@"add"] || [destination isEqualToString:@"new-trigger"] || [destination isEqualToString:@"new"]) {
        [triggersVC addNewItem];
        return;
    }
    
    if ([destination isEqualToString:@"scan"]) {
        NSString *modeParam = [queryParams[@"mode"] lowercaseString] ?: @"camera";
        RCScanMode mode = [modeParam isEqualToString:@"photo"] ? RCScanModePhoto : RCScanModeCamera;
        NSString *session = queryParams[@"session"];
        NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-"];
        BOOL validSession = (session.length > 0 && session.length <= 64 &&
                             [session rangeOfCharacterFromSet:allowed.invertedSet].location == NSNotFound);

        RCScanViewController *scanVC = [[RCScanViewController alloc] initWithMode:mode];
        scanVC.sessionId = validSession ? session : nil;
        __weak RCScanViewController *weakScan = scanVC;
        scanVC.completion = ^(RCScanResultStatus status, NSString *text, NSString *errorMessage) {
            if (validSession) {
                NSString *statusStr = (status == RCScanResultStatusCopied) ? @"copied"
                    : (status == RCScanResultStatusError) ? @"error" : @"cancelled";
                NSMutableDictionary *payload = [NSMutableDictionary dictionaryWithObject:statusStr forKey:@"status"];
                if (text.length) payload[@"text"] = text;
                if (errorMessage.length) payload[@"error"] = errorMessage;
                NSData *json = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
                if (json) {
                    NSString *outPath = [NSString stringWithFormat:@"/var/mobile/tmp/rc-scan-%@.json", session];
                    [[NSFileManager defaultManager] createDirectoryAtPath:@"/var/mobile/tmp"
                                              withIntermediateDirectories:YES
                                                               attributes:nil
                                                                    error:nil];
                    if ([json writeToFile:outPath atomically:YES]) {
                        chmod(outPath.fileSystemRepresentation, 0600);
                    }
                }
                notify_post("com.saihgupr.remotecompanion.scan.done");
            }
            RCLog(@"scan finished status=%ld chars=%lu", (long)status, (unsigned long)text.length);
            UIViewController *presented = weakScan;
            if (presented && presented.presentingViewController) {
                [presented dismissViewControllerAnimated:YES completion:nil];
            }
        };
        [rootNav presentViewController:scanVC animated:YES completion:nil];
        return;
    }

    if ([destination isEqualToString:@"location"]) {
        [rootNav pushViewController:[[RCLocationTriggerViewController alloc] init] animated:NO];
        return;
    }

    if ([destination isEqualToString:@"trigger"]) {
        NSString *key = queryParams[@"key"];
        if (key.length) {
            [triggersVC openTriggerWithKey:key];
        }
        return;
    }
    
    RCSettingsViewController *settingsVC = [[RCSettingsViewController alloc] init];
    UINavigationController *settingsNav = [[UINavigationController alloc] initWithRootViewController:settingsVC];
    settingsNav.modalPresentationStyle = UIModalPresentationFullScreen;
    
    if ([destination isEqualToString:@"settings"]) {
        [rootNav presentViewController:settingsNav animated:NO completion:nil];
        return;
    }

    if ([destination isEqualToString:@"widgets"]) {
        [rootNav presentViewController:settingsNav animated:NO completion:^{
            [settingsNav pushViewController:[[RCWidgetsSettingsViewController alloc] init] animated:NO];
            // Widget Settings on a widget's long-press menu asks for that widget
            NSInteger slot = [queryParams[@"slot"] integerValue];
            NSDictionary *widget = slot > 0 ? [RCWidgetStore slotDictionaryForSlot:slot inConfig:@{ @"widgets": [RCConfigManager sharedManager].widgetsConfig ?: @{} }] : nil;
            if ([widget[@"added"] boolValue]) {
                [settingsNav pushViewController:[[RCWidgetEditorViewController alloc] initWithSlot:slot] animated:NO];
            }
        }];
        return;
    }

    if ([destination isEqualToString:@"assistant"]) {
        NSString *mode = [queryParams[@"mode"] lowercaseString];
        NSString *cmd = [mode isEqualToString:@"type"] ? @"assistant type"
            : ([mode isEqualToString:@"chat"] ? @"assistant chat" : @"assistant talk");
        [[RCServerClient sharedClient] executeCommand:cmd completion:^(__unused NSString *output, __unused NSError *error) {}];
        return;
    }

    if ([destination isEqualToString:@"widget-run"]) {
        NSInteger slot = [queryParams[@"slot"] integerValue];
        NSString *btnId = queryParams[@"btn"] ?: @"";
        [[RCConfigManager sharedManager] loadConfig];
        NSDictionary *config = @{
            @"widgets": [RCConfigManager sharedManager].widgetsConfig ?: @{},
            @"assistantRoutines": [RCConfigManager sharedManager].assistantRoutines ?: @{},
        };
        NSDictionary *btn = [RCWidgetStore buttonDictionaryForSlot:slot buttonId:btnId inConfig:config];
        if (!btn) return;
        NSString *targetType = btn[@"targetType"] ?: @"";
        NSString *targetRef = btn[@"targetRef"] ?: @"";
        if ([targetType isEqualToString:RCWidgetTargetTypeAssistant]) {
            NSString *cmd = [targetRef isEqualToString:@"type"] ? @"assistant type"
                : ([targetRef isEqualToString:@"chat"] ? @"assistant chat" : @"assistant talk");
            [[RCServerClient sharedClient] executeCommand:cmd completion:^(__unused NSString *out, __unused NSError *err) {}];
        } else if ([targetType isEqualToString:RCWidgetTargetTypeRoutine]) {
            if ([RCConfigManager sharedManager].assistantRoutines[targetRef]) {
                NSString *cmd = [@"ask " stringByAppendingString:targetRef];
                [[RCServerClient sharedClient] executeCommand:cmd completion:^(__unused NSString *out, __unused NSError *err) {}];
            }
        } else if (([targetType isEqualToString:RCWidgetTargetTypeWidgetButton] || [targetType isEqualToString:RCWidgetTargetTypeTrigger]) &&
                   targetRef.length && ![targetRef hasPrefix:@"rule_"] && ![targetRef hasPrefix:@"watch_"]) {
            NSString *cmd = [@"trigger " stringByAppendingString:targetRef];
            [[RCServerClient sharedClient] executeCommand:cmd completion:^(__unused NSString *out, __unused NSError *err) {}];
        }
        return;
    }
    
    if ([destination isEqualToString:@"integrations"]) {
        [rootNav presentViewController:settingsNav animated:NO completion:^{
            [settingsNav pushViewController:[[RCIntegrationsViewController alloc] init] animated:NO];
        }];
        return;
    }
    
    if ([destination isEqualToString:@"ha"] || [destination isEqualToString:@"homeassistant"]) {
        [rootNav presentViewController:settingsNav animated:NO completion:^{
            RCIntegrationsViewController *intVC = [[RCIntegrationsViewController alloc] init];
            RCHASettingsViewController *haVC = [[RCHASettingsViewController alloc] init];
            [settingsNav setViewControllers:@[settingsVC, intVC, haVC] animated:NO];
        }];
        return;
    }
    
    if ([destination isEqualToString:@"km"] || [destination isEqualToString:@"keyboardmaestro"]) {
        [rootNav presentViewController:settingsNav animated:NO completion:^{
            RCIntegrationsViewController *intVC = [[RCIntegrationsViewController alloc] init];
            RCKMSettingsViewController *kmVC = [[RCKMSettingsViewController alloc] init];
            [settingsNav setViewControllers:@[settingsVC, intVC, kmVC] animated:NO];
        }];
        return;
    }
    
    if ([destination isEqualToString:@"mqtt"]) {
        [rootNav presentViewController:settingsNav animated:NO completion:^{
            RCIntegrationsViewController *intVC = [[RCIntegrationsViewController alloc] init];
            RCMQTTSettingsViewController *mqttVC = [[RCMQTTSettingsViewController alloc] init];
            [settingsNav setViewControllers:@[settingsVC, intVC, mqttVC] animated:NO];
        }];
        return;
    }
    
    // remotecompanion://addons (Settings > Add-ons), remotecompanion://addon?id=<add-on> (its page),
    // and &setting=<setting> to open one of its settings too
    if ([destination isEqualToString:@"addons"] || [destination isEqualToString:@"addon"]) {
        NSString *addOnId = [queryParams[@"id"] lowercaseString];
        [rootNav presentViewController:settingsNav animated:NO completion:^{
            RCAddOnsViewController *list = [[RCAddOnsViewController alloc] initShowing:RCAddOnsListAll];
            if (!addOnId.length) {
                [settingsNav setViewControllers:@[settingsVC, list] animated:NO];
                return;
            }
            RCAddOnDetailViewController *page = [[RCAddOnDetailViewController alloc] initWithAddOnId:addOnId];
            page.openSettingId = queryParams[@"setting"];
            [settingsNav setViewControllers:@[settingsVC, list, page] animated:NO];
        }];
        return;
    }

    // remotecompanion://layout, icon, banners, buttons, swipes, nfc, security or diagnostics
    // (developer until 4.7): that Settings page.
    // remotecompanion://advanced (Advanced Settings until 4.7) opens Settings.
    NSDictionary<NSString *, NSNumber *> *pages = @{ @"layout": @(RCSettingsPageLayout), @"icon": @(RCSettingsPageIcon), @"banners": @(RCSettingsPageBanners),
        @"buttons": @(RCSettingsPageButtons), @"swipes": @(RCSettingsPageSwipeTriggers), @"swipetriggers": @(RCSettingsPageSwipeTriggers),
        @"nfc": @(RCSettingsPageNFC), @"developer": @(RCSettingsPageDiagnostics), @"diagnostics": @(RCSettingsPageDiagnostics),
        @"security": @(RCSettingsPageSecurity) };
    if (pages[destination] || [destination isEqualToString:@"advanced"]) {
        NSNumber *page = pages[destination];
        [rootNav presentViewController:settingsNav animated:NO completion:^{
            if (page) [settingsNav pushViewController:[RCSettingsPageViewController viewControllerForPage:page.integerValue highlightRowID:nil] animated:NO];
        }];
        return;
    }
    
    if ([destination isEqualToString:@"excluded"] || [destination isEqualToString:@"excludedapps"]) {
        [rootNav presentViewController:settingsNav animated:NO completion:^{
            [settingsNav pushViewController:[[RCExcludedAppsViewController alloc] init] animated:NO];
        }];
        return;
    }

    if ([destination isEqualToString:@"testkit"]) {
        [rootNav presentViewController:settingsNav animated:NO completion:^{
            [settingsNav pushViewController:[[RCTestKitViewController alloc] init] animated:NO];
        }];
        return;
    }
    
    // remotecompanion://webui and backup: those Settings pages
    if ([destination isEqualToString:@"webui"] || [destination isEqualToString:@"backup"]) {
        NSString *subpage = [destination isEqualToString:@"webui"] ? RCSettingsSubpageWebUI : RCSettingsSubpageBackup;
        [rootNav presentViewController:settingsNav animated:NO completion:^{
            [settingsNav pushViewController:[RCSettingsViewController subpage:subpage] animated:NO];
        }];
        return;
    }
    
    if ([destination isEqualToString:@"scroll"]) {
        UIViewController *visibleVC = rootNav.presentedViewController ?: rootNav.topViewController;
        if ([visibleVC isKindOfClass:[UINavigationController class]]) {
            visibleVC = ((UINavigationController *)visibleVC).topViewController;
        }
        
        UITableView *tv = [self findTableViewInView:visibleVC.view];
        if (tv) {
            NSString *pos = queryParams[@"to"] ?: queryParams[@"pos"];
            NSString *offsetStr = queryParams[@"offset"] ?: queryParams[@"y"];
            if ([pos isEqualToString:@"bottom"]) {
                CGPoint bottomOffset = CGPointMake(0, MAX(0, tv.contentSize.height - tv.bounds.size.height + tv.adjustedContentInset.bottom));
                [tv setContentOffset:bottomOffset animated:NO];
            } else if ([pos isEqualToString:@"top"]) {
                [tv setContentOffset:CGPointMake(0, -tv.adjustedContentInset.top) animated:NO];
            } else if (offsetStr.length) {
                CGFloat y = [offsetStr doubleValue];
                [tv setContentOffset:CGPointMake(0, y) animated:NO];
            }
        }
        return;
    }
}

- (UITableView *)findTableViewInView:(UIView *)view {
    if ([view isKindOfClass:[UITableView class]]) {
        return (UITableView *)view;
    }
    for (UIView *subview in view.subviews) {
        UITableView *tv = [self findTableViewInView:subview];
        if (tv) return tv;
    }
    return nil;
}

@end
