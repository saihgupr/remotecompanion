#import "RCWhatsNew.h"
#import "RCConfigManager.h"
#import "RCOnboarding.h"

NSString *const RCWhatsNewDismissedNotification = @"RCWhatsNewDismissedNotification";

static NSString *const kRCWhatsNewSeenKey = @"RCWhatsNewSeenVersion";   // the version whose card was last shown
static NSString *const kRCWhatsNewDismissedKey = @"RCWhatsNewDismissed"; // "t:<id>" / "a:<command>" taken out of New

#pragma mark - The text (approved before each release)

// One entry per version (major.minor). features: the card's rows, each an SF Symbol (the first this
// iOS has), its color, a title and one line. triggers / actions: what New Trigger and Select Action
// show under New. A trigger or action this build doesn't have is simply not shown.
static NSDictionary<NSString *, NSDictionary *> *RCWhatsNewReleases(void) {
    return @{
        @"5.2": @{
            @"features": @[
                @{ @"symbols": @[@"apps.iphone", @"square.grid.2x2.fill"], @"color": @"blue",
                   @"title": @"Home Screen Widgets", @"text": @"Run triggers from buttons on the Home Screen." },
                @{ @"symbols": @[@"sparkles"], @"color": @"purple",
                   @"title": @"Assistant Overlay", @"text": @"Talk or type to RC Assistant over any app." },
                @{ @"symbols": @[@"magnifyingglass.circle.fill", @"magnifyingglass"], @"color": @"teal",
                   @"title": @"Trigger Search", @"text": @"Find triggers and their actions from the Triggers screen." },
                @{ @"symbols": @[@"paperplane.fill"], @"color": @"green",
                   @"title": @"Trigger Sharing", @"text": @"Send a trigger to another device over SSH." },
                @{ @"symbols": @[@"rectangle.split.2x1.fill", @"rectangle.split.2x1"], @"color": @"orange",
                   @"title": @"Landscape Split View", @"text": @"Edit a trigger beside the list in landscape." },
                @{ @"symbols": @[@"iphone.radiowaves.left.and.right", @"waveform"], @"color": @"indigo",
                   @"title": @"Haptic Patterns", @"text": @"Choose how each trigger vibrates, or tap out your own." },
                @{ @"symbols": @[@"text.bubble.fill"], @"color": @"teal",
                   @"title": @"Custom Banner Text", @"text": @"Change the title, message and icon of an action's banner." },
            ],
            @"triggers": @[@"Widget Trigger"],
            @"actions": @[@"assistant talk", @"assistant type"],
        },
        @"5.1": @{
            @"features": @[
                @{ @"symbols": @[@"text.viewfinder", @"doc.text.magnifyingglass"], @"color": @"blue",
                   @"title": @"Text Scanning", @"text": @"Copy text from the camera, a photo or a file." },
                @{ @"symbols": @[@"sparkles"], @"color": @"purple",
                   @"title": @"Assistant on Other Devices", @"text": @"Name another device to run a request there." },
                @{ @"symbols": @[@"desktopcomputer"], @"color": @"teal",
                   @"title": @"Assistant for Mac", @"text": @"Send requests to your devices from a Mac app." },
                @{ @"symbols": @[@"puzzlepiece.extension.fill", @"puzzlepiece.fill"], @"color": @"green",
                   @"title": @"Add-on Phrases", @"text": @"Add-ons can teach the assistant phrases of their own." },
                @{ @"symbols": @[@"network"], @"color": @"indigo",
                   @"title": @"Rules in the Web UI", @"text": @"Create and edit rules from a browser." },
                @{ @"symbols": @[@"moon.stars.fill"], @"color": @"yellow",
                   @"title": @"Night Shift", @"text": @"Turn Night Shift on or off and set its warmth." },
                @{ @"symbols": @[@"square.and.arrow.down.fill"], @"color": @"orange",
                   @"title": @"Get Add-ons", @"text": @"Find add-ons and open them in Sileo or Zebra." },
            ],
            @"actions": @[@"scan camera", @"scan photo", @"night shift toggle", @"__SET_NIGHT_SHIFT_WARMTH__"],
        },
        @"5.0": @{
            @"features": @[
                @{ @"symbols": @[@"wand.and.stars"], @"color": @"purple",
                   @"title": @"Rules", @"text": @"Replace or add to a trigger's actions whenever your conditions match." },
                @{ @"symbols": @[@"terminal.fill", @"terminal"], @"color": @"blue",
                   @"title": @"Command and Log Rules", @"text": @"Also run a rule when a command or live log line contains text you choose." },
                @{ @"symbols": @[@"waveform.circle.fill", @"waveform"], @"color": @"indigo",
                   @"title": @"RC Assistant", @"text": @"Control your device in plain English with rc ask, rc chat or the Web UI." },
                @{ @"symbols": @[@"app.badge.fill", @"app.fill"], @"color": @"orange",
                   @"title": @"App Menu Items", @"text": @"Add custom actions with icons to any app's long-press menu." },
                @{ @"symbols": @[@"timer"], @"color": @"teal",
                   @"title": @"Wait in Minutes and Hours", @"text": @"Set delays in minutes or hours, and stop a Wait Until when time runs out." },
                @{ @"symbols": @[@"ipad", @"rectangle.portrait"], @"color": @"green",
                   @"title": @"iPad Portrait Top", @"text": @"Shift status bar gestures down in portrait on iPad." },
            ],
        },
        @"4.9": @{
            @"features": @[
                @{ @"symbols": @[@"location.circle.fill", @"location.fill"], @"color": @"green",
                   @"title": @"Location Triggers", @"text": @"Run a trigger when you arrive at or leave a place." },
                @{ @"symbols": @[@"arrow.left.arrow.right.circle.fill", @"arrow.left.arrow.right"], @"color": @"blue",
                   @"title": @"Transfer and Pull Playback", @"text": @"Hand off YouTube, Music or Spotify to another device." },
                @{ @"symbols": @[@"hand.draw.fill", @"hand.draw"], @"color": @"indigo",
                   @"title": @"Multi-Finger Gestures", @"text": @"Use two to five fingers for taps, swipes, rotations and slides." },
                @{ @"symbols": @[@"faceid", @"touchid", @"lock.shield.fill"], @"color": @"teal",
                   @"title": @"Authenticate Action", @"text": @"Require Face ID, Touch ID or passcode before actions run." },
                @{ @"symbols": @[@"speaker.wave.2.circle.fill", @"speaker.wave.2.fill"], @"color": @"orange",
                   @"title": @"Audio to iPhone / iPad", @"text": @"Switch audio back to this device's speaker in one step." },
                @{ @"symbols": @[@"sun.max.fill"], @"color": @"yellow",
                   @"title": @"Brightness Up and Down", @"text": @"Step screen brightness by percentage from triggers or scripts." },
                @{ @"symbols": @[@"waveform.circle.fill", @"waveform"], @"color": @"purple",
                   @"title": @"Keep Audio When Locked", @"text": @"Keep video app audio playing while the screen locks." },
                @{ @"symbols": @[@"square.grid.2x2.fill"], @"color": @"green",
                   @"title": @"More Tweaks and History", @"text": @"Hide AssistiveTouch, Control Center gap, rail styles and Version History." },
            ],
            @"triggers": @[@"Location"],
            @"actions": @[@"player transfer", @"player pull", @"airplay iphone", @"__AUTHENTICATE__", @"brightness up", @"brightness down"],
        },
        @"4.8": @{
            @"features": @[
                @{ @"symbols": @[@"link.circle.fill", @"link"], @"color": @"indigo",
                   @"title": @"Chained Triggers", @"text": @"Run actions when other triggers happen one after another." },
                @{ @"drawn": @"island", @"symbols": @[@"capsule.fill"], @"color": @"purple",
                   @"title": @"Dynamic Island", @"text": @"Run actions only while a Live Activity is in the island." },
                @{ @"symbols": @[@"list.bullet.rectangle.fill", @"list.bullet.rectangle"], @"color": @"blue",
                   @"title": @"Choose from Menu", @"text": @"Pick from a menu of options while a trigger runs." },
                @{ @"symbols": @[@"a.circle.fill", @"tag.fill"], @"color": @"orange",
                   @"title": @"Letter Tags", @"text": @"Put a letter on any trigger's icon to tell it apart." },
                @{ @"symbols": @[@"magnifyingglass.circle.fill", @"magnifyingglass"], @"color": @"teal",
                   @"title": @"Spotlight and Reachability", @"text": @"Open Spotlight, or bring the screen down within reach." },
                @{ @"symbols": @[@"flashlight.on.fill"], @"color": @"yellow",
                   @"title": @"Flashlight Levels and Dance Party", @"text": @"Set the torch's brightness, or let it follow the music." },
                @{ @"symbols": @[@"gearshape.2.fill", @"gearshape.fill"], @"color": @"green",
                   @"title": @"New Settings", @"text": @"Settings laid out like iOS, and Layout set screen by screen." },
            ],
            @"triggers": @[@"Chained Trigger"],
            @"actions": @[@"__CHOOSE_MENU__", @"spotlight", @"reachability", @"dance party toggle"],
        },
        @"4.6": @{
            @"features": @[
                @{ @"symbols": @[@"airplane.circle.fill", @"airplane"], @"color": @"orange",
                   @"title": @"Airplane Mode Triggers", @"text": @"Run actions when Airplane Mode turns on or off." },
                @{ @"symbols": @[@"iphone.landscape", @"rotate.right.fill", @"rotate.right"], @"color": @"blue",
                   @"title": @"Physical Orientation", @"text": @"Triggers for how the phone is held, and Set Orientation to turn the screen." },
                @{ @"symbols": @[@"switch.2"], @"color": @"indigo",
                   @"title": @"Control Center Button", @"text": @"A Control Center button of your own that runs a trigger." },
                @{ @"symbols": @[@"text.viewfinder", @"doc.text.viewfinder"], @"color": @"green",
                   @"title": @"Text on Screen", @"text": @"Tap, wait for or copy any text on screen, and check for it in If." },
                @{ @"symbols": @[@"sparkles"], @"color": @"purple",
                   @"title": @"MCP Server", @"text": @"Let an AI assistant see the screen and run commands from your computer." },
                @{ @"symbols": @[@"timer.circle.fill", @"timer"], @"color": @"red",
                   @"title": @"Timer", @"text": @"Start a Clock timer from an action." },
                @{ @"symbols": @[@"bell.badge.fill"], @"color": @"pink",
                   @"title": @"Real Notifications", @"text": @"Notify now posts a standard iOS notification." },
            ],
            @"triggers": @[@"trigger_device_airplane_on", @"trigger_device_airplane_off",
                           @"trigger_device_orientation_portrait_up", @"trigger_device_orientation_landscape_left",
                           @"trigger_device_orientation_landscape_right", @"trigger_device_orientation_portrait_upside_down",
                           @"Control Center Button", @"Action Sequence Edited"],
            @"actions": @[@"__SET_ORIENTATION__", @"__TIMER__", @"__SCREEN_TAP__", @"__SCREEN_WAIT__", @"screen copy rect", @"screen copy"],
        },
    };
}

// Version History (Settings): every version's highlights, newest first. A version with a What's New
// entry shows that card's rows; the rest have theirs here. Only versions up to this build's show.
static NSArray<NSDictionary *> *RCVersionHistory(void) {
    NSDictionary *releases = RCWhatsNewReleases();
    return @[
        @{ @"version": @"5.2", @"features": releases[@"5.2"][@"features"] },
        @{ @"version": @"5.1", @"features": releases[@"5.1"][@"features"] },
        @{ @"version": @"5.0", @"features": releases[@"5.0"][@"features"] },
        @{ @"version": @"4.9", @"features": releases[@"4.9"][@"features"] },
        @{ @"version": @"4.8", @"features": releases[@"4.8"][@"features"] },
        @{ @"version": @"4.7", @"date": @"December 2026", @"features": @[
            @{ @"symbols": @[@"rectangle.split.3x1.fill", @"rectangle.split.3x1"], @"color": @"blue",
               @"title": @"Status Bar Zones", @"text": @"Tap, double tap or swipe one part of the status bar." },
            @{ @"symbols": @[@"arrow.down.circle.fill", @"arrow.down"], @"color": @"indigo",
               @"title": @"Swipe Down Triggers", @"text": @"Swipe down at the top or bottom edge to run a trigger." },
            @{ @"symbols": @[@"bell.fill"], @"color": @"teal",
               @"title": @"Notification Center Action", @"text": @"Open or close Notification Center from any trigger." },
            @{ @"symbols": @[@"applewatch"], @"color": @"green",
               @"title": @"Apple Watch", @"text": @"Run triggers from the watch, and control it from actions." },
            @{ @"symbols": @[@"hand.point.up.left.fill", @"hand.tap.fill"], @"color": @"orange",
               @"title": @"Long Press App Icon", @"text": @"Hold an app's icon on the Home Screen to run a trigger." },
            @{ @"symbols": @[@"wand.and.stars"], @"color": @"purple",
               @"title": @"Tweaks", @"text": @"Optional iOS behavior changes, off until turned on." },
            @{ @"symbols": @[@"arrow.uturn.backward.circle.fill", @"arrow.uturn.backward"], @"color": @"blue",
               @"title": @"Undo and Redo", @"text": @"Step back through changes to an action sequence." },
        ] },
        @{ @"version": @"4.6", @"date": @"November 2026", @"features": releases[@"4.6"][@"features"] },
        @{ @"version": @"4.5", @"date": @"November 2026", @"features": @[
            @{ @"symbols": @[@"puzzlepiece.extension.fill", @"puzzlepiece.fill"], @"color": @"green",
               @"title": @"Add-ons", @"text": @"Other tweaks and apps can add actions and triggers of their own." },
            @{ @"symbols": @[@"externaldrive.fill", @"tray.full.fill"], @"color": @"blue",
               @"title": @"Full Backup and Restore", @"text": @"One file holds everything, for a new phone or a fresh start." },
            @{ @"symbols": @[@"plus.circle.fill"], @"color": @"orange",
               @"title": @"A Clean Start", @"text": @"Triggers appear only once they're added." },
            @{ @"symbols": @[@"antenna.radiowaves.left.and.right"], @"color": @"indigo",
               @"title": @"Remote RC", @"text": @"Run actions on another device with RemoteCompanion." },
            @{ @"symbols": @[@"plus.square.on.square"], @"color": @"teal",
               @"title": @"Duplicate Actions", @"text": @"Copy an action in place from its menu." },
        ] },
        @{ @"version": @"4.4", @"date": @"November 2026", @"features": @[
            @{ @"symbols": @[@"square.grid.2x2.fill"], @"color": @"blue",
               @"title": @"Compact Layout", @"text": @"Show triggers and actions as a grid of tiles." },
            @{ @"symbols": @[@"iphone"], @"color": @"indigo",
               @"title": @"Trigger Icons", @"text": @"Each trigger is drawn as the button or gesture it uses." },
            @{ @"symbols": @[@"hand.draw.fill", @"hand.draw"], @"color": @"orange",
               @"title": @"Gesture Recorder", @"text": @"Record taps and swipes, then play them back from an action." },
            @{ @"symbols": @[@"phone.circle.fill", @"phone.fill"], @"color": @"green",
               @"title": @"Calls, Focus and Battery", @"text": @"Triggers for phone calls, Focus changes and charge levels." },
            @{ @"symbols": @[@"repeat.circle.fill", @"repeat"], @"color": @"purple",
               @"title": @"Loops and Variables", @"text": @"Repeat blocks, wait on conditions and keep values between steps." },
            @{ @"symbols": @[@"clock.arrow.circlepath"], @"color": @"teal",
               @"title": @"Run History", @"text": @"See what's running now and what ran before." },
            @{ @"symbols": @[@"network"], @"color": @"red",
               @"title": @"REST API Call", @"text": @"Call any web address with a method, headers and body." },
        ] },
        @{ @"version": @"4.1", @"date": @"October 2026", @"features": @[
            @{ @"symbols": @[@"car.fill"], @"color": @"blue",
               @"title": @"CarPlay", @"text": @"Triggers and a condition for connecting to CarPlay." },
            @{ @"symbols": @[@"checkmark.seal.fill"], @"color": @"green",
               @"title": @"Test Kit", @"text": @"Check triggers, toggles and gestures right on the phone." },
            @{ @"symbols": @[@"square.stack.fill"], @"color": @"indigo",
               @"title": @"Shortcuts Built In", @"text": @"Run shortcuts in the background without SpringCuts." },
            @{ @"symbols": @[@"arrow.clockwise.circle.fill", @"arrow.clockwise"], @"color": @"orange",
               @"title": @"When Triggered Again", @"text": @"Choose what a running trigger does when it fires again." },
            @{ @"symbols": @[@"arrow.triangle.branch"], @"color": @"teal",
               @"title": @"Keep Default Action", @"text": @"A button can run actions and still do what iOS does." },
            @{ @"symbols": @[@"wave.3.right.circle.fill", @"wave.3.right"], @"color": @"purple",
               @"title": @"NFC Tags", @"text": @"An experimental tag reader that keeps Apple Pay working." },
            @{ @"symbols": @[@"lock.shield.fill", @"lock.fill"], @"color": @"red",
               @"title": @"Web UI Access", @"text": @"Choose which networks can reach the Web UI." },
        ] },
        @{ @"version": @"4.0", @"date": @"October 2026", @"features": @[
            @{ @"symbols": @[@"timer"], @"color": @"orange",
               @"title": @"Button Timing", @"text": @"Tune how quickly presses and holds are recognized." },
            @{ @"symbols": @[@"speaker.wave.2.fill"], @"color": @"pink",
               @"title": @"Sound and Haptics", @"text": @"Ringer, haptics and noise control actions in one place." },
            @{ @"symbols": @[@"rectangle.stack.fill"], @"color": @"blue",
               @"title": @"A New Look", @"text": @"Redesigned screens, with categories to jump between." },
            @{ @"symbols": @[@"app.badge.fill", @"app.fill"], @"color": @"green",
               @"title": @"App Exit and Audio Output", @"text": @"Triggers for leaving an app or changing where sound plays." },
            @{ @"symbols": @[@"questionmark.diamond.fill", @"questionmark.diamond"], @"color": @"purple",
               @"title": @"More Conditions", @"text": @"More ways to decide what an action sequence does." },
        ] },
        @{ @"version": @"3.7", @"date": @"October 2026", @"features": @[
            @{ @"symbols": @[@"wrench.and.screwdriver.fill", @"wrench.fill"], @"color": @"blue",
               @"title": @"Reliability", @"text": @"Steadier buttons and gestures, and better support for iOS 17." },
        ] },
        @{ @"version": @"3.6", @"date": @"September 2026", @"features": @[
            @{ @"symbols": @[@"antenna.radiowaves.left.and.right"], @"color": @"green",
               @"title": @"MQTT", @"text": @"Send and receive MQTT messages as actions and triggers." },
            @{ @"symbols": @[@"speaker.wave.3.fill"], @"color": @"blue",
               @"title": @"Volume Sequences", @"text": @"Press the volume buttons in a pattern to run a trigger." },
            @{ @"symbols": @[@"camera.fill"], @"color": @"indigo",
               @"title": @"Lock Screen Camera", @"text": @"Run a trigger when the camera opens from the lock screen." },
            @{ @"symbols": @[@"location.fill"], @"color": @"teal",
               @"title": @"Location Services", @"text": @"Turn Location Services on or off from an action." },
            @{ @"symbols": @[@"pause.circle.fill"], @"color": @"orange",
               @"title": @"Disable Actions", @"text": @"Turn an action off without deleting it." },
            @{ @"symbols": @[@"exclamationmark.shield.fill", @"shield.fill"], @"color": @"red",
               @"title": @"Safe Mode", @"text": @"Enter Safe Mode from an action or the Web UI." },
        ] },
        @{ @"version": @"3.5", @"date": @"August 2026", @"features": @[
            @{ @"symbols": @[@"bolt.fill"], @"color": @"yellow",
               @"title": @"Power Triggers", @"text": @"Run a trigger when a charger connects or disconnects." },
            @{ @"symbols": @[@"music.note"], @"color": @"pink",
               @"title": @"SneakyCam and AudioStream", @"text": @"Actions for two more apps." },
            @{ @"symbols": @[@"doc.text.magnifyingglass"], @"color": @"teal",
               @"title": @"Live Log", @"text": @"Watch the phone's log as it happens in the Web UI." },
        ] },
        @{ @"version": @"3.4", @"date": @"June 2026", @"features": @[
            @{ @"symbols": @[@"text.bubble.fill"], @"color": @"blue",
               @"title": @"Toasts", @"text": @"A banner drops down to confirm an action." },
            @{ @"symbols": @[@"sensor.fill", @"iphone.radiowaves.left.and.right"], @"color": @"green",
               @"title": @"Pocket Detection", @"text": @"Know when the phone is in a pocket, and act on it." },
            @{ @"symbols": @[@"arrow.triangle.branch"], @"color": @"purple",
               @"title": @"Else If", @"text": @"Check one condition after another." },
            @{ @"symbols": @[@"circle.lefthalf.filled", @"circle.lefthalf.fill"], @"color": @"indigo",
               @"title": @"Appearance", @"text": @"Switch between light and dark from an action." },
            @{ @"symbols": @[@"hand.tap.fill"], @"color": @"orange",
               @"title": @"Status Bar Double Tap", @"text": @"Double tap the status bar to run a trigger." },
        ] },
        @{ @"version": @"3.3", @"date": @"June 2026", @"features": @[
            @{ @"symbols": @[@"lock.fill"], @"color": @"blue",
               @"title": @"Lock and Unlock Triggers", @"text": @"Run a trigger when the phone locks or unlocks." },
            @{ @"symbols": @[@"play.circle.fill"], @"color": @"pink",
               @"title": @"Media Triggers", @"text": @"Run a trigger when music plays, pauses or changes track." },
            @{ @"symbols": @[@"arrow.uturn.left.circle.fill"], @"color": @"orange",
               @"title": @"Previous App", @"text": @"Go back to the app used just before." },
        ] },
        @{ @"version": @"3.2", @"date": @"May 2026", @"features": @[
            @{ @"symbols": @[@"shield.lefthalf.filled", @"shield.fill"], @"color": @"purple",
               @"title": @"Roothide", @"text": @"Works on Roothide jailbreaks too." },
            @{ @"symbols": @[@"cursorarrow.click.2", @"cursorarrow.click"], @"color": @"blue",
               @"title": @"Right-Click Menus", @"text": @"Manage actions faster in the Web UI." },
            @{ @"symbols": @[@"paintpalette.fill"], @"color": @"orange",
               @"title": @"New Icons", @"text": @"Refreshed icons throughout." },
        ] },
        @{ @"version": @"3.1", @"date": @"May 2026", @"features": @[
            @{ @"symbols": @[@"lock.open.fill"], @"color": @"green",
               @"title": @"Steadier Unlocking", @"text": @"Unlock Device works more reliably." },
            @{ @"symbols": @[@"link"], @"color": @"blue",
               @"title": @"Better Links", @"text": @"Web addresses open more reliably." },
        ] },
        @{ @"version": @"3.0", @"date": @"April 2026", @"features": @[
            @{ @"symbols": @[@"calendar.badge.clock", @"calendar"], @"color": @"red",
               @"title": @"Scheduled Triggers", @"text": @"Run actions at set times on chosen days." },
            @{ @"symbols": @[@"bell.badge.fill"], @"color": @"pink",
               @"title": @"Notification Triggers", @"text": @"Run actions when an app sends a notification." },
            @{ @"symbols": @[@"globe.americas.fill", @"globe"], @"color": @"indigo",
               @"title": @"Triggers in the Web UI", @"text": @"Create, rename and delete triggers from a browser." },
            @{ @"symbols": @[@"airplayaudio"], @"color": @"blue",
               @"title": @"AirPlay", @"text": @"Connect to AirPlay speakers and TVs from an action." },
            @{ @"symbols": @[@"flashlight.on.fill"], @"color": @"yellow",
               @"title": @"Flashlight Brightness", @"text": @"Set how bright the torch shines." },
        ] },
        @{ @"version": @"2.4", @"date": @"March 2026", @"features": @[
            @{ @"symbols": @[@"iphone.radiowaves.left.and.right"], @"color": @"orange",
               @"title": @"Shake", @"text": @"Shake the phone to run a trigger." },
            @{ @"symbols": @[@"arrow.up.forward.app.fill", @"app.fill"], @"color": @"blue",
               @"title": @"App Launch", @"text": @"Run a trigger when an app opens." },
            @{ @"symbols": @[@"arrow.triangle.branch"], @"color": @"purple",
               @"title": @"Else", @"text": @"An If can run other actions when its condition isn't met." },
        ] },
        @{ @"version": @"2.3", @"date": @"March 2026", @"features": @[
            @{ @"symbols": @[@"wave.3.right.circle.fill", @"wave.3.right"], @"color": @"purple",
               @"title": @"NFC, Wi-Fi and Bluetooth", @"text": @"Run actions from a tag, a network or a nearby device." },
            @{ @"symbols": @[@"questionmark.diamond.fill", @"questionmark.diamond"], @"color": @"green",
               @"title": @"If", @"text": @"Run actions only when a condition is met." },
            @{ @"symbols": @[@"paintbrush.fill"], @"color": @"indigo",
               @"title": @"A Refined Look", @"text": @"A monochrome design, with colors to adjust." },
        ] },
        @{ @"version": @"2.2", @"date": @"February 2026", @"features": @[
            @{ @"symbols": @[@"star.fill"], @"color": @"yellow",
               @"title": @"Favorites", @"text": @"Keep the most used triggers at the top." },
            @{ @"symbols": @[@"arrow.left.and.right"], @"color": @"blue",
               @"title": @"Bottom Bar Swipes", @"text": @"Swipe along the bottom bar to run a trigger." },
            @{ @"symbols": @[@"terminal.fill"], @"color": @"red",
               @"title": @"Run as Root", @"text": @"Terminal commands can run as root." },
            @{ @"symbols": @[@"chevron.left.forwardslash.chevron.right", @"curlybraces"], @"color": @"purple",
               @"title": @"Lua Bridge", @"text": @"Lua scripts can call into iOS directly." },
        ] },
        @{ @"version": @"2.1", @"date": @"February 2026", @"features": @[
            @{ @"symbols": @[@"pencil.circle.fill"], @"color": @"blue",
               @"title": @"Edit Actions", @"text": @"Tap an action to change it." },
            @{ @"symbols": @[@"iphone"], @"color": @"green",
               @"title": @"iOS 14 and Rootful", @"text": @"Works on iOS 14 and rootful jailbreaks." },
            @{ @"symbols": @[@"ipad.landscape", @"ipad"], @"color": @"indigo",
               @"title": @"iPad", @"text": @"Full support for iPad, in either orientation." },
            @{ @"symbols": @[@"curlybraces"], @"color": @"orange",
               @"title": @"Code Editor", @"text": @"A redesigned editor for Terminal and Lua." },
        ] },
        @{ @"version": @"2.0", @"date": @"February 2026", @"features": @[
            @{ @"symbols": @[@"touchid"], @"color": @"red",
               @"title": @"Touch ID Triggers", @"text": @"Tap or hold the sensor to run a trigger." },
            @{ @"symbols": @[@"plus.circle.fill"], @"color": @"orange",
               @"title": @"Power and Volume", @"text": @"Press Power with a volume button to run a trigger." },
            @{ @"symbols": @[@"bell.slash.fill"], @"color": @"pink",
               @"title": @"Ringer Switch", @"text": @"Run a trigger when the switch moves." },
            @{ @"symbols": @[@"mic.circle.fill", @"mic.fill"], @"color": @"purple",
               @"title": @"Siri", @"text": @"Activate Siri from an action." },
            @{ @"symbols": @[@"magnifyingglass"], @"color": @"blue",
               @"title": @"Search", @"text": @"Find actions and shortcuts by name." },
        ] },
        @{ @"version": @"1.1", @"date": @"January 2026", @"features": @[
            @{ @"symbols": @[@"speaker.wave.2.fill"], @"color": @"blue",
               @"title": @"Volume Combo", @"text": @"Press both volume buttons together to run a trigger." },
        ] },
        @{ @"version": @"1.0", @"date": @"January 2026", @"features": @[
            @{ @"symbols": @[@"house.circle.fill", @"house.fill"], @"color": @"blue",
               @"title": @"Home Button Clicks", @"text": @"Several quick clicks each run their own trigger." },
            @{ @"symbols": @[@"arrow.up.forward.app.fill", @"app.fill"], @"color": @"green",
               @"title": @"Open App", @"text": @"Open any app from a trigger." },
            @{ @"symbols": @[@"terminal.fill"], @"color": @"orange",
               @"title": @"RC Commands", @"text": @"Control the phone from a terminal or a Custom Command." },
            @{ @"symbols": @[@"switch.2"], @"color": @"indigo",
               @"title": @"Toggles", @"text": @"Turn system settings on or off from an action." },
        ] },
    ];
}

// A first install: what RemoteCompanion is, on the same card
static NSArray<NSDictionary *> *RCWhatsNewWelcomeFeatures(void) {
    return @[
        @{ @"symbols": @[@"hand.tap.fill"], @"color": @"blue",
           @"title": @"Triggers", @"text": @"Buttons, gestures, apps, places and times can each start something." },
        @{ @"symbols": @[@"bolt.circle.fill", @"bolt.fill"], @"color": @"orange",
           @"title": @"Actions", @"text": @"Each trigger runs a list of actions, from media and settings to scripts." },
        @{ @"symbols": @[@"puzzlepiece.extension.fill", @"square.grid.2x2.fill"], @"color": @"green",
           @"title": @"Ready-made Pieces", @"text": @"Add-ons, Shortcuts, Home Assistant and more plug in as actions." },
        @{ @"symbols": @[@"globe.americas.fill", @"globe"], @"color": @"indigo",
           @"title": @"Web UI", @"text": @"Set everything up from a computer on the same Wi-Fi." },
    ];
}

#pragma mark - The card

@interface RCWhatsNewViewController : UIViewController
- (instancetype)initWithTitle:(NSString *)title subtitle:(NSString *)subtitle features:(NSArray<NSDictionary *> *)features button:(NSString *)button;
@end

@interface RCWhatsNewViewController ()
@property (nonatomic, copy) NSString *cardTitle;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSArray<NSDictionary *> *features;
@property (nonatomic, copy) NSString *buttonTitle;
@property (nonatomic, strong) NSArray<UIView *> *rows;
@property (nonatomic, assign) BOOL played;
@end

static UIColor *RCWhatsNewColor(NSString *name) {
    NSDictionary *colors = @{ @"blue": [UIColor systemBlueColor], @"orange": [UIColor systemOrangeColor], @"green": [UIColor systemGreenColor],
                              @"indigo": [UIColor systemIndigoColor], @"red": [UIColor systemRedColor], @"pink": [UIColor systemPinkColor],
                              @"purple": [UIColor systemPurpleColor], @"teal": [UIColor systemTealColor], @"yellow": [UIColor systemYellowColor] };
    return colors[name] ?: [UIColor systemBlueColor];
}

static UIImage *RCWhatsNewSymbol(NSArray<NSString *> *names) {
    for (NSString *name in names) {
        UIImage *image = [UIImage systemImageNamed:name];
        if (image) return image;
    }
    return [UIImage systemImageNamed:@"star.fill"];
}

// Drawn where no symbol shows it. "island": the top of an iPhone, the Dynamic Island in it (its
// camera a dot at the right end)
static UIImage *RCWhatsNewDrawn(NSString *name, CGFloat side) {
    if (![name isEqualToString:@"island"]) return nil;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *rendererContext) {
        CGContextRef context = rendererContext.CGContext;
        CGFloat k = side / 40.0;
        [[UIColor blackColor] setStroke];
        [[UIColor blackColor] setFill];
        // The phone's top, its sides running off the bottom
        UIBezierPath *phone = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(4 * k, 5 * k, 32 * k, 46 * k) cornerRadius:10 * k];
        phone.lineWidth = 2.6 * k;
        [phone stroke];
        // The island
        UIBezierPath *island = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(11 * k, 10.5 * k, 18 * k, 7 * k) cornerRadius:3.5 * k];
        [island fill];
        CGContextSetBlendMode(context, kCGBlendModeClear);
        CGContextFillEllipseInRect(context, CGRectMake(23.6 * k, 12.6 * k, 2.8 * k, 2.8 * k));
        CGContextSetBlendMode(context, kCGBlendModeNormal);
        // A tap on it
        CGContextSetAlpha(context, 0.55);
        UIBezierPath *ring = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(13 * k, 22 * k, 14 * k, 14 * k)];
        ring.lineWidth = 2 * k;
        [ring stroke];
        CGContextSetAlpha(context, 1);
        CGContextFillEllipseInRect(context, CGRectMake(17 * k, 26 * k, 6 * k, 6 * k));
    }];
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

// One feature: its icon, then its title over a line of text
static UIView *RCWhatsNewFeatureRow(NSDictionary *feature) {
    UIColor *color = RCWhatsNewColor(feature[@"color"]);
    UIImage *drawn = RCWhatsNewDrawn(feature[@"drawn"], 40);
    UIImageView *icon = [[UIImageView alloc] initWithImage:drawn ?: RCWhatsNewSymbol(feature[@"symbols"])];
    UIImageSymbolConfiguration *size = [UIImageSymbolConfiguration configurationWithPointSize:30 weight:UIImageSymbolWeightRegular];
    // Two tones of its color where iOS has them (15 and later), as Apple's own What's New does
    if (@available(iOS 15.0, *)) size = [size configurationByApplyingConfiguration:[UIImageSymbolConfiguration configurationWithHierarchicalColor:color]];
    icon.preferredSymbolConfiguration = size;
    icon.tintColor = color;
    icon.contentMode = drawn ? UIViewContentModeScaleAspectFit : UIViewContentModeCenter;
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    [icon.widthAnchor constraintEqualToConstant:46].active = YES;
    [icon.heightAnchor constraintEqualToConstant:40].active = YES;

    UILabel *title = [[UILabel alloc] init];
    title.text = feature[@"title"];
    title.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    title.numberOfLines = 0;
    UILabel *text = [[UILabel alloc] init];
    text.text = feature[@"text"];
    text.font = [UIFont systemFontOfSize:15];
    text.textColor = [UIColor secondaryLabelColor];
    text.numberOfLines = 0;
    UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:@[title, text]];
    words.axis = UILayoutConstraintAxisVertical;
    words.spacing = 2;

    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[icon, words]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 16;
    row.isAccessibilityElement = YES;
    row.accessibilityLabel = [NSString stringWithFormat:@"%@. %@", feature[@"title"], feature[@"text"]];
    return row;
}

@implementation RCWhatsNewViewController

- (instancetype)initWithTitle:(NSString *)title subtitle:(NSString *)subtitle features:(NSArray<NSDictionary *> *)features button:(NSString *)button {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _cardTitle = [title copy];
        _subtitle = [subtitle copy];
        _features = [features copy];
        _buttonTitle = [button copy];
        self.modalPresentationStyle = UIModalPresentationPageSheet;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = YES;
    [self.view addSubview:scroll];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 26;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];

    UILabel *title = [[UILabel alloc] init];
    title.text = self.cardTitle;
    title.font = [UIFont systemFontOfSize:34 weight:UIFontWeightBold];
    title.textAlignment = NSTextAlignmentCenter;
    title.numberOfLines = 0;
    title.adjustsFontForContentSizeCategory = YES;
    [stack addArrangedSubview:title];
    if (self.subtitle.length) {
        UILabel *subtitle = [[UILabel alloc] init];
        subtitle.text = self.subtitle;
        subtitle.font = [UIFont systemFontOfSize:17];
        subtitle.textColor = [UIColor secondaryLabelColor];
        subtitle.textAlignment = NSTextAlignmentCenter;
        subtitle.numberOfLines = 0;
        [stack addArrangedSubview:subtitle];
        [stack setCustomSpacing:12 afterView:title];
    }
    [stack setCustomSpacing:40 afterView:stack.arrangedSubviews.lastObject];

    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *feature in self.features) {
        UIView *row = RCWhatsNewFeatureRow(feature);
        [stack addArrangedSubview:row];
        [rows addObject:row];
    }
    self.rows = rows;

    // The button stays at the bottom, over the list's end
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [button setTitle:self.buttonTitle forState:UIControlStateNormal];
    [button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    button.backgroundColor = [UIColor systemBlueColor];
    button.layer.cornerRadius = 14;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    [button addTarget:self action:@selector(done) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:button];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:button.topAnchor constant:-12],
        [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:56],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-20],
        [stack.leadingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.leadingAnchor constant:40],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.trailingAnchor constant:-40],
        [stack.widthAnchor constraintLessThanOrEqualToConstant:520],
        [button.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:24],
        [button.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-24],
        [button.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-16],
        [button.heightAnchor constraintEqualToConstant:52],
    ]];
}

// The rows come in one after another the first time the card shows (still with Reduce Motion)
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (self.played || UIAccessibilityIsReduceMotionEnabled()) return;
    for (UIView *row in self.rows) {
        row.alpha = 0;
        row.transform = CGAffineTransformMakeTranslation(0, 14);
    }
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.played) return;
    self.played = YES;
    [self.rows enumerateObjectsUsingBlock:^(UIView *row, NSUInteger i, BOOL *stop) {
        [UIView animateWithDuration:0.45 delay:0.08 * i usingSpringWithDamping:0.9 initialSpringVelocity:0
                            options:UIViewAnimationOptionAllowUserInteraction animations:^{
            row.alpha = 1;
            row.transform = CGAffineTransformIdentity;
        } completion:nil];
    }];
}

- (void)done {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

#pragma mark - Version History

@interface RCVersionHistoryViewController : UIViewController
@property (nonatomic, copy) NSArray<NSDictionary *> *versions;
@end

@interface RCVersionHistoryViewController () <UITableViewDataSource>
@property (nonatomic, strong) NSArray<NSArray *> *rows; // each a version or a feature, and the space above it
@end

@implementation RCVersionHistoryViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Version History";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    RCConfigManager *cm = [RCConfigManager sharedManager];
    CGFloat mainBG = [cm tweakValueForKey:@"mainBackground" defaultVal:0.09];
    self.view.backgroundColor = [cm tweakColorForKey:@"settingsBackground" defaultVal:mainBG];

    // A table, so only the rows on screen are made: making every version's at once held up the
    // screen's slide in
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *version in self.versions) {
        [rows addObject:@[version, @(rows.count ? 44 : 16)]];
        for (NSDictionary *feature in version[@"features"]) [rows addObject:@[feature, @22]];
    }
    self.rows = rows;
    UITableView *table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    table.backgroundColor = [UIColor clearColor];
    table.separatorStyle = UITableViewCellSeparatorStyleNone;
    table.allowsSelection = NO;
    table.rowHeight = UITableViewAutomaticDimension;
    table.estimatedRowHeight = 70;
    table.contentInset = UIEdgeInsetsMake(0, 0, 40, 0);
    table.dataSource = self;
    [self.view addSubview:table];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.rows.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"row"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"row"];
    cell.backgroundColor = [UIColor clearColor];
    for (UIView *view in [cell.contentView.subviews copy]) [view removeFromSuperview];
    NSDictionary *item = self.rows[indexPath.row][0];
    UIView *row = item[@"version"] ? [self headingFor:item] : RCWhatsNewFeatureRow(item);
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:row];
    UILayoutGuide *safe = cell.contentView.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [row.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:[self.rows[indexPath.row][1] doubleValue]],
        [row.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor],
        [row.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:28],
        [row.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-28],
    ]];
    return cell;
}

- (UIView *)headingFor:(NSDictionary *)version {
    UILabel *heading = [[UILabel alloc] init];
    heading.text = [@"Version " stringByAppendingString:version[@"version"]];
    heading.font = [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
    heading.adjustsFontForContentSizeCategory = YES;
    heading.accessibilityTraits = UIAccessibilityTraitHeader;
    UILabel *when = [[UILabel alloc] init];
    when.text = [version[@"version"] isEqualToString:[RCWhatsNew currentRelease]] ? @"This Version" : version[@"date"];
    when.font = [UIFont systemFontOfSize:15];
    when.textColor = [UIColor secondaryLabelColor];
    UIStackView *head = [[UIStackView alloc] initWithArrangedSubviews:when.text.length ? @[heading, when] : @[heading]];
    head.axis = UILayoutConstraintAxisVertical;
    head.spacing = 2;
    return head;
}

@end

#pragma mark - When it shows

@implementation RCWhatsNew

// "4.6.0" -> "4.6"
+ (NSString *)currentRelease {
    NSString *version = [[NSBundle mainBundle] infoDictionary][@"CFBundleShortVersionString"] ?: @"";
    NSArray *parts = [version componentsSeparatedByString:@"."];
    return parts.count >= 2 ? [NSString stringWithFormat:@"%@.%@", parts[0], parts[1]] : version;
}

+ (NSDictionary *)currentEntry {
    return RCWhatsNewReleases()[[self currentRelease]];
}

+ (NSString *)whatsNewTitle {
    return [NSString stringWithFormat:@"What's New in %@", [self currentRelease]];
}

+ (BOOL)hasWhatsNew {
    return [[self currentEntry][@"features"] count] > 0;
}

+ (void)present:(UIViewController *)card from:(UIViewController *)host {
    UIViewController *top = host;
    while (top.presentedViewController) top = top.presentedViewController;
    [top presentViewController:card animated:YES completion:nil];
}

+ (void)showWhatsNewFrom:(UIViewController *)host {
    NSDictionary *entry = [self currentEntry];
    if (![entry[@"features"] count]) return;
    [self present:[[RCWhatsNewViewController alloc] initWithTitle:[self whatsNewTitle] subtitle:nil features:entry[@"features"] button:@"Continue"] from:host];
}

// "4.6" < "4.10": compared part by part
+ (BOOL)release:(NSString *)release isAtMost:(NSString *)other {
    return [release compare:other options:NSNumericSearch] != NSOrderedDescending;
}

+ (NSArray<NSDictionary *> *)historyUpToNow {
    NSString *current = [self currentRelease];
    NSMutableArray *shown = [NSMutableArray array];
    for (NSDictionary *version in RCVersionHistory()) {
        if ([version[@"features"] count] && [self release:version[@"version"] isAtMost:current]) [shown addObject:version];
    }
    return shown;
}

+ (BOOL)hasVersionHistory {
    return [self historyUpToNow].count > 0;
}

+ (UIViewController *)versionHistoryViewController {
    RCVersionHistoryViewController *controller = [[RCVersionHistoryViewController alloc] init];
    controller.versions = [self historyUpToNow];
    return controller;
}

+ (void)showIfNeededFrom:(UIViewController *)host {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *current = [self currentRelease];
    NSString *seen = [defaults stringForKey:kRCWhatsNewSeenKey];
    if ([seen isEqualToString:current]) return;
    [defaults setObject:current forKey:kRCWhatsNewSeenKey];
    // Never seen a card: a first install, unless triggers were already set up (an update from a
    // version before this card)
    BOOL firstInstall = !seen && [[RCConfigManager sharedManager] allConfiguredTriggerKeys].count == 0;
    if (firstInstall) {
        // The onboarding carousel stands in for the welcome. This version already counts as
        // seen, so neither comes back on the next launch.
        if ([RCOnboarding needsToShow]) {
            [RCOnboarding showFrom:host];
            return;
        }
        [self present:[[RCWhatsNewViewController alloc] initWithTitle:@"Welcome to RemoteCompanion"
                                                             subtitle:@"Make your iPhone's buttons, gestures and more do what you want."
                                                             features:RCWhatsNewWelcomeFeatures() button:@"Get Started"] from:host];
        return;
    }
    [self showWhatsNewFrom:host];
}

#pragma mark - New items

+ (NSMutableSet<NSString *> *)dismissed {
    NSArray *saved = [[NSUserDefaults standardUserDefaults] arrayForKey:kRCWhatsNewDismissedKey];
    return [NSMutableSet setWithArray:[saved isKindOfClass:[NSArray class]] ? saved : @[]];
}

+ (void)dismissIds:(NSArray<NSString *> *)ids {
    if (!ids.count) return;
    NSMutableSet *dismissed = [self dismissed];
    NSUInteger before = dismissed.count;
    [dismissed addObjectsFromArray:ids];
    if (dismissed.count == before) return;
    [[NSUserDefaults standardUserDefaults] setObject:dismissed.allObjects forKey:kRCWhatsNewDismissedKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:RCWhatsNewDismissedNotification object:nil];
}

+ (BOOL)isNewTrigger:(NSString *)itemId {
    if (!itemId.length || ![[self currentEntry][@"triggers"] containsObject:itemId]) return NO;
    return ![[self dismissed] containsObject:[@"t:" stringByAppendingString:itemId]];
}

+ (BOOL)isNewAction:(NSString *)command {
    if (!command.length || ![[self currentEntry][@"actions"] containsObject:command]) return NO;
    return ![[self dismissed] containsObject:[@"a:" stringByAppendingString:command]];
}

+ (void)dismissTrigger:(NSString *)itemId { if (itemId) [self dismissTriggers:@[itemId]]; }
+ (void)dismissAction:(NSString *)command { if (command) [self dismissActions:@[command]]; }

+ (void)dismissTriggers:(NSArray<NSString *> *)itemIds {
    NSMutableArray *ids = [NSMutableArray array];
    for (NSString *itemId in itemIds) [ids addObject:[@"t:" stringByAppendingString:itemId]];
    [self dismissIds:ids];
}

+ (void)dismissActions:(NSArray<NSString *> *)commands {
    NSMutableArray *ids = [NSMutableArray array];
    for (NSString *command in commands) [ids addObject:[@"a:" stringByAppendingString:command]];
    [self dismissIds:ids];
}

// Red and small, like an app's notification badge, to sit on a tile's top right corner
+ (UILabel *)newTag {
    UILabel *tag = [[UILabel alloc] init];
    tag.text = @"NEW";
    tag.font = [UIFont systemFontOfSize:8.5 weight:UIFontWeightHeavy];
    tag.textColor = [UIColor whiteColor];
    tag.backgroundColor = [UIColor systemRedColor];
    tag.textAlignment = NSTextAlignmentCenter;
    tag.clipsToBounds = YES;
    CGSize size = [tag.text sizeWithAttributes:@{ NSFontAttributeName: tag.font }];
    tag.frame = CGRectMake(0, 0, ceil(size.width) + 8, 14);
    tag.layer.cornerRadius = 7;
    tag.isAccessibilityElement = NO;
    tag.userInteractionEnabled = NO;
    return tag;
}

// A list row's mark: a small red dot, as on an app with something new
+ (UIView *)newDot {
    UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 10)];
    dot.backgroundColor = [UIColor systemRedColor];
    dot.layer.cornerRadius = 5;
    dot.userInteractionEnabled = NO;
    dot.isAccessibilityElement = NO;
    return dot;
}

// The tag tight on a tile's own top right corner, just over its edges, as on a Home Screen app
+ (void)pinTag:(UIView *)tag toCornerOf:(UIView *)tile in:(UIView *)container {
    CGSize size = tag.bounds.size;
    tag.translatesAutoresizingMaskIntoConstraints = NO;
    tag.layer.zPosition = 10; // over the tile beside it
    [container addSubview:tag];
    [NSLayoutConstraint activateConstraints:@[
        // Above the tile's own corner mark (its chevron or check, 7 points in), clear of it
        [tag.trailingAnchor constraintEqualToAnchor:tile.trailingAnchor constant:4],
        [tag.topAnchor constraintEqualToAnchor:tile.topAnchor constant:-7],
        [tag.widthAnchor constraintEqualToConstant:size.width],
        [tag.heightAnchor constraintEqualToConstant:size.height],
    ]];
}

+ (void)pinTag:(UIView *)tag toIcon:(UIView *)icon in:(UIView *)container {
    CGSize size = tag.bounds.size;
    tag.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:tag];
    [NSLayoutConstraint activateConstraints:@[
        // A little in from the icon's top right, the dot mostly over the corner
        [tag.centerXAnchor constraintEqualToAnchor:icon.trailingAnchor constant:-1],
        [tag.centerYAnchor constraintEqualToAnchor:icon.topAnchor constant:3],
        [tag.widthAnchor constraintEqualToConstant:size.width],
        [tag.heightAnchor constraintEqualToConstant:size.height],
    ]];
}

+ (void)placeTag:(UIView *)tag onIcon:(UIView *)icon {
    if (!tag || !icon || icon.hidden || CGRectIsEmpty(icon.frame)) { tag.hidden = YES; return; }
    CGRect frame = [icon.superview convertRect:icon.frame toView:tag.superview];
    // The icon's top right corner, the dot mostly over it
    tag.center = CGPointMake(CGRectGetMaxX(frame) - 1, CGRectGetMinY(frame) + 3);
    tag.hidden = NO;
    [tag.superview bringSubviewToFront:tag];
}

@end
