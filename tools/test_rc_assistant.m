#import <Foundation/Foundation.h>
#import "RCAssistant.h"

static int g_total = 0;
static int g_failed = 0;

static void check(BOOL cond, NSString *name, NSString *detail) {
    g_total++;
    if (!cond) {
        g_failed++;
        fprintf(stderr, "FAIL [%s]: %s\n", [name UTF8String], [detail UTF8String]);
    }
}

static RCAssistantContext *makeTestContext(int *appsCalls, int *triggersCalls, int *btCalls, int *airplayCalls, int *focusCalls, int *clientsCalls) {
    RCAssistantContext *ctx = [[RCAssistantContext alloc] init];
    ctx.hasSavedPasscode = YES;
    ctx.deviceKind = @"iPhone";
    ctx.routines = @{
        @"goodnight": @"dnd on; brightness 15; lock",
        @"bad routine": @"respring"
    };

    ctx.appsProvider = ^NSArray<NSDictionary<NSString *, id> *> * {
        if (appsCalls) (*appsCalls)++;
        return @[
            @{@"name": @"Spotify", @"bundleId": @"com.spotify.client"},
            @{@"name": @"YouTube", @"bundleId": @"com.google.ios.youtube"},
            @{@"name": @"PodcastThis", @"bundleId": @"com.saihgupr.podcastthis"},
            @{@"name": @"RemoteCompanion", @"bundleId": @"com.saihgupr.remotecompanion"},
            @{@"name": @"Music", @"bundleId": @"com.apple.Music"},
            @{@"name": @"MusicRemote", @"bundleId": @"com.saihgupr.musicremote"},
            @{@"name": @"Settings", @"bundleId": @"com.apple.Preferences"},
            @{@"name": @"Camera", @"bundleId": @"com.apple.camera"},
            @{@"name": @"Messages", @"bundleId": @"com.apple.MobileSMS"},
            @{@"name": @"Frigate Events", @"bundleId": @"", @"url": @"http://192.168.1.10:5000/events", @"isWebClip": @YES},
        ];
    };
    ctx.triggersProvider = ^NSArray<NSDictionary<NSString *, id> *> * {
        if (triggersCalls) (*triggersCalls)++;
        return @[
            @{@"id": @"bedtime_routine", @"name": @"Bedtime Routine", @"hasPrivileged": @NO, @"hasHardBlocked": @NO},
            @{@"id": @"desk_lamp", @"name": @"Desk Lamp", @"hasPrivileged": @NO, @"hasHardBlocked": @NO},
            @{@"id": @"secret_ssh", @"name": @"Deploy Server", @"hasPrivileged": @YES, @"hasHardBlocked": @YES},
            @{@"id": @"priv_unlock", @"name": @"Morning Unlock", @"hasPrivileged": @YES, @"hasHardBlocked": @NO},
        ];
    };
    ctx.bluetoothProvider = ^NSArray<NSString *> * {
        if (btCalls) (*btCalls)++;
        return @[@"AirPods Pro", @"XM3 Headphones", @"Living Room Speaker"];
    };
    ctx.airplayProvider = ^NSArray<NSString *> * {
        if (airplayCalls) (*airplayCalls)++;
        return @[@"Bedroom Speaker", @"Living Room TV", @"Kitchen HomePod", @"Computer Speaker"];
    };
    ctx.focusProvider = ^NSArray<NSString *> * {
        if (focusCalls) (*focusCalls)++;
        return @[@"Work", @"Sleep", @"Personal", @"Fitness"];
    };
    ctx.remoteClientsProvider = ^NSArray<NSDictionary<NSString *, id> *> * {
        if (clientsCalls) (*clientsCalls)++;
        return @[
            @{@"id": @"11111111-1111-1111-1111-111111111111", @"name": @"iPad"},
            @{@"id": @"22222222-2222-2222-2222-222222222222", @"name": @"Desk"},
        ];
    };
    ctx.hasAddOnActionProvider = ^BOOL(NSString *addOnId, NSString *command) {
        if ([addOnId isEqualToString:@"zefy"]) {
            return [@[@"name", @"liked songs", @"random", @"radio",
                      @"status", @"sleep", @"shuffle", @"repeat", @"like",
                      @"album open", @"album queue", @"artist open", @"artist queue"] containsObject:command];
        }
        if ([addOnId isEqualToString:@"music"]) {
            return [@[@"name", @"queue album", @"queue artist", @"append album", @"append artist", @"love"] containsObject:command];
        }
        if ([addOnId isEqualToString:@"mixer"]) {
            return [@[@"volume", @"playback"] containsObject:command];
        }
        if ([addOnId isEqualToString:@"handoff"]) {
            return [@[@"connect", @"summon", @"switch on", @"switch off", @"switch toggle"] containsObject:command];
        }
        if ([addOnId isEqualToString:@"cookbook"]) {
            return [@"switch" isEqualToString:command];
        }
        if ([addOnId isEqualToString:@"xfinity"]) {
            return [@"tune" isEqualToString:command];
        }
        return NO;
    };
    ctx.addOnPhrasesProvider = ^NSArray<NSDictionary<NSString *, id> *> * {
        return @[
            @{ @"phrase": @"move headphones here", @"command": @"handoff connect", @"name": @"Connect Headphones Here", @"intent": @"addon_handoff_connect" },
            @{ @"phrase": @"move headphones to {device}", @"command": @"handoff connect", @"name": @"Connect Headphones Here", @"intent": @"addon_handoff_connect" },
            @{ @"phrase": @"connect headphones to {device}", @"command": @"handoff connect", @"name": @"Connect Headphones Here", @"intent": @"addon_handoff_connect" },
            @{ @"phrase": @"toggle cookbook", @"command": @"cookbook switch", @"name": @"Switch", @"intent": @"addon_cookbook_switch" },
            @{ @"phrase": @"connect headphones to {input}", @"command": @"handoff summon", @"name": @"Summon Headphones to Device", @"intent": @"addon_handoff_summon", @"capture": @YES },
            @{ @"phrase": @"turn on audio handoff", @"command": @"handoff switch on", @"name": @"Automatic Switching On", @"intent": @"addon_handoff_switch_on" },
            @{ @"phrase": @"turn off audio handoff", @"command": @"handoff switch off", @"name": @"Automatic Switching Off", @"intent": @"addon_handoff_switch_off" },
            @{ @"phrase": @"play {input} on xfinity stream", @"command": @"xfinity tune", @"name": @"Tune Channel", @"intent": @"addon_xfinity_tune", @"capture": @YES },
            @{ @"phrase": @"play {input} on stream on {device}", @"command": @"xfinity tune", @"name": @"Tune Channel", @"intent": @"addon_xfinity_tune", @"capture": @YES },
            @{ @"phrase": @"play {input} on stream", @"command": @"xfinity tune", @"name": @"Tune Channel", @"intent": @"addon_xfinity_tune", @"capture": @YES },
            @{ @"phrase": @"watch {input} on {device}", @"command": @"xfinity tune", @"name": @"Tune Channel", @"intent": @"addon_xfinity_tune", @"capture": @YES },
            @{ @"phrase": @"{input} on xfinity", @"command": @"xfinity tune", @"name": @"Tune Channel", @"intent": @"addon_xfinity_tune", @"capture": @YES },
        ];
    };
    return ctx;
}

static void assertStepCmd(NSString *utterance, RCAssistantContext *ctx, RCAssistantPolicy *pol, NSString *expectedCmd, NSString *label) {
    RCAssistantPlan *plan = RCAssistantParse(utterance, ctx, pol);
    check(plan.ok && plan.steps.count == 1 && [plan.steps[0].command isEqualToString:expectedCmd],
          label,
          [NSString stringWithFormat:@"input='%@' -> ok=%d code=%@ steps=%@ (expected '%@')",
           utterance, plan.ok, plan.code, plan.steps.count ? plan.steps[0].command : @"<none>", expectedCmd]);
}

static void assertTwoStepCmds(NSString *utterance, RCAssistantContext *ctx, RCAssistantPolicy *pol, NSString *expectedCmd1, NSString *expectedCmd2, NSString *label) {
    RCAssistantPlan *plan = RCAssistantParse(utterance, ctx, pol);
    check(plan.ok && plan.steps.count == 2 &&
          [plan.steps[0].command isEqualToString:expectedCmd1] &&
          [plan.steps[1].command isEqualToString:expectedCmd2],
          label,
          [NSString stringWithFormat:@"input='%@' -> ok=%d code=%@ count=%lu s0=%@ s1=%@ (expected '%@', '%@')",
           utterance, plan.ok, plan.code, (unsigned long)plan.steps.count,
           plan.steps.count > 0 ? plan.steps[0].command : @"<none>",
           plan.steps.count > 1 ? plan.steps[1].command : @"<none>",
           expectedCmd1, expectedCmd2]);
}

static void assertCode(NSString *utterance, RCAssistantContext *ctx, RCAssistantPolicy *pol, NSString *expectedCode, NSString *label) {
    RCAssistantPlan *plan = RCAssistantParse(utterance, ctx, pol);
    check(!plan.ok && [plan.code isEqualToString:expectedCode],
          label,
          [NSString stringWithFormat:@"input='%@' -> ok=%d code=%@ (expected '%@')",
           utterance, plan.ok, plan.code, expectedCode]);
}

int main(void) {
    @autoreleasepool {
        int appsCalls = 0, triggersCalls = 0, btCalls = 0, airplayCalls = 0, focusCalls = 0, clientsCalls = 0;
        RCAssistantContext *ctx = makeTestContext(&appsCalls, &triggersCalls, &btCalls, &airplayCalls, &focusCalls, &clientsCalls);
        RCAssistantPolicy *pol = [RCAssistantPolicy defaultPolicy];

        // 1. Lazy provider efficiency: common commands must NOT touch appsProvider or airplayProvider!
        assertStepCmd(@"turn on flashlight", ctx, pol, @"flashlight on", @"flashlight_on");
        assertStepCmd(@"turn off lpm", ctx, pol, @"low power mode off", @"lpm_off");
        assertStepCmd(@"hey google, remote companion turn on flashlight", ctx, pol, @"flashlight on", @"wake_flashlight");
        assertStepCmd(@"wake phone", ctx, pol, @"unlock", @"wake_phone");
        assertCode(@"open iphone", ctx, pol, @"unlock_disabled", @"open_iphone_disabled");
        check(appsCalls == 0, @"lazy_apps_not_called", [NSString stringWithFormat:@"appsCalls=%d", appsCalls]);
        check(airplayCalls == 0, @"lazy_airplay_not_called", [NSString stringWithFormat:@"airplayCalls=%d", airplayCalls]);
        check(btCalls == 0, @"lazy_bt_not_called", [NSString stringWithFormat:@"btCalls=%d", btCalls]);
        check(focusCalls == 0, @"lazy_focus_not_called", [NSString stringWithFormat:@"focusCalls=%d", focusCalls]);
        check(triggersCalls == 0, @"lazy_triggers_not_called", [NSString stringWithFormat:@"triggersCalls=%d", triggersCalls]);
        // "wake phone" and "open iphone" name a device word, so the (config-only, memoized
        // per parse) client list is consulted for those two; nothing else here may touch it.
        check(clientsCalls == 2, @"lazy_clients_only_for_device_words", [NSString stringWithFormat:@"clientsCalls=%d", clientsCalls]);

        // 2. Flashlight variations & non-hijack of room lights
        assertStepCmd(@"torch off", ctx, pol, @"flashlight off", @"torch_off");
        assertStepCmd(@"toggle flash", ctx, pol, @"flashlight toggle", @"toggle_flash");
        assertStepCmd(@"flashlight", ctx, pol, @"flashlight toggle", @"bare_flashlight");
        assertStepCmd(@"flashlight max", ctx, pol, @"flashlight max", @"flashlight_max");
        assertStepCmd(@"set flashlight to 50%", ctx, pol, @"flashlight 50", @"flashlight_50pct");
        assertStepCmd(@"set flashlight to fifty percent", ctx, pol, @"flashlight 50", @"flashlight_fifty_pct");
        assertStepCmd(@"dim flashlight", ctx, pol, @"flashlight down", @"flashlight_down");
        assertStepCmd(@"brighten flashlight", ctx, pol, @"flashlight up", @"flashlight_up");
        assertStepCmd(@"is flashlight on", ctx, pol, @"flashlight status", @"flashlight_status");
        assertStepCmd(@"turn on dance party", ctx, pol, @"dance party on", @"dance_party_on");
        assertCode(@"turn on the lights", ctx, pol, @"no_match", @"room_lights_not_flashlight");

        // 3. Natural phrasing & synonyms (LPM, DND, Rotate, Dark/Light mode, Connectivity)
        assertStepCmd(@"disable low power mode", ctx, pol, @"low power mode off", @"disable_lpm");
        assertStepCmd(@"shut off battery saver", ctx, pol, @"low power mode off", @"shut_off_battery_saver");
        assertStepCmd(@"turn lpm off", ctx, pol, @"low power mode off", @"turn_lpm_off");
        assertStepCmd(@"lpm off", ctx, pol, @"low power mode off", @"lpm_off_short");
        assertStepCmd(@"is lpm on", ctx, pol, @"low power mode status", @"is_lpm_on");
        assertStepCmd(@"enable quiet mode", ctx, pol, @"dnd on", @"quiet_mode_on");
        assertStepCmd(@"turn off do not disturb", ctx, pol, @"dnd off", @"dnd_off");
        assertStepCmd(@"flip dark mode", ctx, pol, @"appearance toggle", @"flip_dark_mode");
        assertStepCmd(@"turn on dark mode", ctx, pol, @"appearance dark", @"dark_mode_on");
        assertStepCmd(@"turn off dark mode", ctx, pol, @"appearance light", @"dark_mode_off");
        assertStepCmd(@"turn off auto rotate", ctx, pol, @"rotate lock", @"auto_rotate_off");
        assertStepCmd(@"turn on auto rotate", ctx, pol, @"rotate unlock", @"auto_rotate_on");
        assertStepCmd(@"turn on rotation lock", ctx, pol, @"rotate lock", @"rotation_lock_on");
        assertStepCmd(@"flight mode on", ctx, pol, @"airplane on", @"flight_mode_on");
        assertStepCmd(@"turn off wi-fi please", ctx, pol, @"wifi off", @"wifi_off");
        assertStepCmd(@"enable bluetooth", ctx, pol, @"bluetooth on", @"bt_on");
        assertStepCmd(@"disable mobile data", ctx, pol, @"cellular off", @"cellular_off");
        assertStepCmd(@"turn on gps", ctx, pol, @"location on", @"gps_on");
        assertStepCmd(@"noise cancellation on", ctx, pol, @"anc on", @"anc_on");
        assertStepCmd(@"enable transparency mode", ctx, pol, @"anc transparency", @"anc_transparency");

        // 4. Typo tolerance + short-acronym protection
        assertStepCmd(@"turn off low pwer mode", ctx, pol, @"low power mode off", @"typo_lpm");
        assertStepCmd(@"turn on flashlite", ctx, pol, @"flashlight on", @"typo_flashlight");
        assertStepCmd(@"set brighness to 50", ctx, pol, @"brightness 50", @"typo_brightness");
        assertCode(@"turn off am", ctx, pol, @"no_match", @"short_acronym_am_no_match");
        assertCode(@"turn on id", ctx, pol, @"no_match", @"short_acronym_id_no_match");

        // 5. Wake-word, politeness & spoken-number normalization
        assertStepCmd(@"rc could you please set volume to fifty percent", ctx, pol, @"volume 50", @"spoken_volume_50");
        assertStepCmd(@"volume twenty five", ctx, pol, @"volume 25", @"spoken_volume_25");
        assertStepCmd(@"louder", ctx, pol, @"vol up", @"louder");
        assertStepCmd(@"quieter", ctx, pol, @"vol down", @"quieter");
        assertStepCmd(@"dim screen", ctx, pol, @"brightness down", @"dim_screen");
        assertStepCmd(@"set brightness to half", ctx, pol, @"brightness 50", @"brightness_half");
        assertStepCmd(@"mute phone", ctx, pol, @"mute on", @"mute_on");
        assertStepCmd(@"unmute", ctx, pol, @"mute off", @"mute_off");
        assertStepCmd(@"silent mode", ctx, pol, @"ringer silent", @"ringer_silent");

        // 6. Timers (including spoken numbers & compound duration non-splitting)
        assertStepCmd(@"set a timer for five minutes", ctx, pol, @"timer 5m", @"timer_5m");
        assertStepCmd(@"set a timer for 1 hour and 30 minutes", ctx, pol, @"timer 1h30m", @"timer_1h30m");
        assertStepCmd(@"timer 20 minutes called pasta", ctx, pol, @"timer 20m --label \"pasta\"", @"timer_labeled");
        assertStepCmd(@"pause timer", ctx, pol, @"timer pause", @"timer_pause");
        assertStepCmd(@"stop timer", ctx, pol, @"timer stop", @"timer_stop");
        assertStepCmd(@"how much time left on timer", ctx, pol, @"timer status", @"timer_status");

        // 7. Media & quick system actions
        assertStepCmd(@"pause", ctx, pol, @"pause", @"media_pause");
        assertStepCmd(@"pause music", ctx, pol, @"mixer playback pause -- com.apple.Music", @"media_pause_music_app");
        assertStepCmd(@"next song", ctx, pol, @"next", @"media_next");
        assertStepCmd(@"what's playing", ctx, pol, @"player info", @"media_info");
        assertStepCmd(@"player info", ctx, pol, @"player info", @"media_info_literal");
        assertStepCmd(@"player status", ctx, pol, @"player info", @"media_info_status");
        assertStepCmd(@"like this song", ctx, pol, @"player like", @"media_like");
        assertStepCmd(@"take a screenshot", ctx, pol, @"screenshot", @"screenshot");
        assertStepCmd(@"how much battery", ctx, pol, @"battery status", @"battery_status");
        assertStepCmd(@"apple watch battery", ctx, pol, @"watch battery", @"watch_battery");
        assertStepCmd(@"clear notifications", ctx, pol, @"clear-notifications", @"clear_notifs");
        assertStepCmd(@"open control center", ctx, pol, @"open control center", @"control_center");
        assertStepCmd(@"go home", ctx, pol, @"home", @"home");
        assertStepCmd(@"close current app", ctx, pol, @"kill current", @"kill_current");

        // 8. Unlock gating matrix
        assertCode(@"open my phone", ctx, pol, @"unlock_disabled", @"unlock_disabled_my_phone");
        assertCode(@"unlock iphone", ctx, pol, @"unlock_disabled", @"unlock_disabled_unlock");
        assertStepCmd(@"wake screen", ctx, pol, @"unlock", @"wake_allowed_without_optin");
        assertStepCmd(@"lock iphone", ctx, pol, @"lock", @"lock_iphone");
        assertStepCmd(@"iphone lock", ctx, pol, @"lock", @"lock_iphone_reversed");
        assertStepCmd(@"iphone off", ctx, pol, @"lock", @"iphone_off_locks");
        assertStepCmd(@"phone off", ctx, pol, @"lock", @"phone_off_locks");
        assertStepCmd(@"iphone on", ctx, pol, @"unlock", @"iphone_on_wakes");
        assertCode(@"iphone unlock", ctx, pol, @"unlock_disabled", @"unlock_disabled_reversed");
        assertStepCmd(@"iphone toggle", ctx, pol, @"lock-toggle", @"iphone_toggle");
        assertStepCmd(@"toggle iphone", ctx, pol, @"lock-toggle", @"toggle_iphone");
        assertStepCmd(@"lock toggle", ctx, pol, @"lock-toggle", @"lock_toggle_phrase");
        assertStepCmd(@"is phone locked", ctx, pol, @"is-locked", @"is_locked");

        RCAssistantPolicy *unlockPol = [RCAssistantPolicy defaultPolicy];
        unlockPol.allowUnlock = YES;
        ctx.hasSavedPasscode = NO;
        assertCode(@"open iphone", ctx, unlockPol, @"passcode_not_set", @"unlock_missing_passcode");

        ctx.hasSavedPasscode = YES;
        RCAssistantPlan *unlockPlan = RCAssistantParse(@"hey google, rc open iphone", ctx, unlockPol);
        check(unlockPlan.ok && unlockPlan.steps.count == 1 &&
              [unlockPlan.steps[0].command isEqualToString:@"unlock saved"] &&
              unlockPlan.steps[0].requiresUnlockOptIn && unlockPlan.steps[0].requiresToken,
              @"unlock_saved_enabled",
              @"Expected unlock saved with requiresUnlockOptIn & requiresToken");
        assertStepCmd(@"iphone unlock", ctx, unlockPol, @"unlock saved", @"unlock_reversed_enabled");

        // 9. Apps & Web Clips (all installed apps + CamelCase + Web Clips + ambiguity)
        assertStepCmd(@"open podcast this", ctx, pol, @"open com.saihgupr.podcastthis", @"app_camelcase_split");
        assertStepCmd(@"open podcastthis", ctx, pol, @"open com.saihgupr.podcastthis", @"app_camelcase_compact");
        assertStepCmd(@"open frigate events", ctx, pol, @"url http://192.168.1.10:5000/events", @"webclip_frigate_events");
        assertStepCmd(@"open spotfy", ctx, pol, @"open com.spotify.client", @"app_typo_spotify");
        assertStepCmd(@"open yt", ctx, pol, @"open com.google.ios.youtube", @"app_short_alias_yt");
        assertStepCmd(@"close youtube", ctx, pol, @"kill com.google.ios.youtube", @"app_close_youtube");
        assertStepCmd(@"close safari tabs", ctx, pol, @"safari close-tabs", @"safari_close_tabs");
        assertStepCmd(@"close all safari tabs", ctx, pol, @"safari close-tabs", @"safari_close_all_tabs");
        assertStepCmd(@"quit safari tabs", ctx, pol, @"safari close-tabs", @"safari_quit_tabs");
        assertStepCmd(@"clear safari history for today", ctx, pol, @"safari clear-history today", @"safari_clear_history_today");
        assertStepCmd(@"clear safari history", ctx, pol, @"safari clear-history all-time", @"safari_clear_history_all_time");
        assertStepCmd(@"clear safari history for the last hour", ctx, pol, @"safari clear-history last-hour", @"safari_clear_history_last_hour");
        assertStepCmd(@"erase safari history today and yesterday", ctx, pol, @"safari clear-history today-and-yesterday", @"safari_clear_history_today_yesterday");
        assertStepCmd(@"close all youtube", ctx, pol, @"kill com.google.ios.youtube", @"app_close_all_youtube_retry");
        assertStepCmd(@"open spotify app", ctx, pol, @"open com.spotify.client", @"app_open_spotify_app_retry");
        assertStepCmd(@"open music", ctx, pol, @"open com.apple.Music", @"app_exact_wins_over_prefix");
        assertCode(@"open musi", ctx, pol, @"ambiguous", @"app_ambiguous_musi");

        // 10. Focus, Bluetooth, AirPlay, Triggers, Shortcuts
        assertStepCmd(@"turn on work focus", ctx, pol, @"focus on Work", @"focus_work_on");
        assertStepCmd(@"turn on work focus for 1 hour", ctx, pol, @"focus on Work for 1 hour", @"focus_work_one_hour");
        assertStepCmd(@"turn on work focus for 90 minutes", ctx, pol, @"focus on Work for 90 minutes", @"focus_work_minutes");
        assertStepCmd(@"turn on work focus until i leave", ctx, pol, @"focus on Work until leave", @"focus_work_until_leave");
        assertStepCmd(@"turn on work focus until this evening", ctx, pol, @"focus on Work until evening", @"focus_work_until_evening");
        assertStepCmd(@"focus off", ctx, pol, @"focus off", @"focus_off");
        assertStepCmd(@"connect airpods", ctx, pol, @"bluetooth connect AirPods Pro", @"bt_connect_airpods");
        assertStepCmd(@"disconnect xm3 headphones", ctx, pol, @"bluetooth disconnect XM3 Headphones", @"bt_disconnect_xm3");
        assertStepCmd(@"airplay to iphone", ctx, pol, @"airplay iphone", @"airplay_iphone");
        assertStepCmd(@"stop airplay", ctx, pol, @"airplay disconnect", @"airplay_disconnect");
        assertStepCmd(@"airplay to bedroom speaker", ctx, pol, @"airplay connect Bedroom Speaker", @"airplay_bedroom");
        assertStepCmd(@"computer speaker", ctx, pol, @"airplay connect Computer Speaker", @"airplay_bare_computer_speaker");
        assertStepCmd(@"iphone computer speakers", ctx, pol, @"airplay connect Computer Speaker", @"airplay_iphone_computer_speakers");
        assertStepCmd(@"connect computer speaker", ctx, pol, @"airplay connect Computer Speaker", @"airplay_connect_computer_speaker");
        // Audio output destination, the phrasing the Audio Output action stands behind
        assertStepCmd(@"set playback to bedroom speaker", ctx, pol, @"airplay connect Bedroom Speaker", @"audio_out_set_playback_speaker");
        assertStepCmd(@"set audio to bedroom speaker", ctx, pol, @"airplay connect Bedroom Speaker", @"audio_out_set_audio_speaker");
        assertStepCmd(@"set audio output to bedroom speaker", ctx, pol, @"airplay connect Bedroom Speaker", @"audio_out_set_audio_output_speaker");
        assertStepCmd(@"switch audio to bedroom speaker", ctx, pol, @"airplay connect Bedroom Speaker", @"audio_out_switch_audio_speaker");
        assertStepCmd(@"switch audio to iphone", ctx, pol, @"airplay iphone", @"audio_out_switch_audio_self");
        assertStepCmd(@"audio to iphone", ctx, pol, @"airplay iphone", @"audio_out_audio_to_self");
        assertStepCmd(@"set playback to device", ctx, pol, @"airplay iphone", @"audio_out_set_playback_device");
        assertStepCmd(@"switch audio to airpods", ctx, pol, @"bluetooth connect AirPods Pro", @"audio_out_switch_audio_bluetooth");
        assertStepCmd(@"switch to spotify", ctx, pol, @"open com.spotify.client", @"switch_to_app_opens");
        assertStepCmd(@"run trigger bedtime", ctx, pol, @"trigger bedtime_routine", @"trigger_explicit");
        assertStepCmd(@"desk lamp", ctx, pol, @"trigger desk_lamp", @"trigger_fallback");
        assertCode(@"run trigger deploy server", ctx, pol, @"blocked", @"trigger_hard_blocked");

        RCAssistantPlan *privTrig = RCAssistantParse(@"run trigger morning unlock", ctx, pol);
        check(privTrig.ok && privTrig.steps.count == 1 && privTrig.steps[0].requiresToken,
              @"trigger_privileged_flags_token",
              @"Expected privileged trigger to set requiresToken=YES");

        // 11. Compound commands & maxSteps cap
        RCAssistantPlan *compound = RCAssistantParse(@"turn on flashlight and lock phone", ctx, pol);
        check(compound.ok && compound.steps.count == 2 &&
              [compound.steps[0].command isEqualToString:@"flashlight on"] &&
              [compound.steps[1].command isEqualToString:@"lock"],
              @"compound_two_steps",
              @"Expected flashlight on + lock");

        RCAssistantPlan *capped = RCAssistantParse(@"turn on flashlight; pause; lock; wifi off", ctx, pol);
        check(capped.ok && capped.steps.count == 3, @"compound_max_steps_3", @"Expected max 3 steps");

        // 12. Custom routines (single/multi-step + safety rejection)
        RCAssistantPlan *routineGood = RCAssistantParse(@"goodnight", ctx, pol);
        check(routineGood.ok && routineGood.steps.count == 3 &&
              [routineGood.steps[0].command isEqualToString:@"dnd on"] &&
              [routineGood.steps[1].command isEqualToString:@"brightness 15"] &&
              [routineGood.steps[2].command isEqualToString:@"lock"],
              @"routine_goodnight",
              @"Expected goodnight routine 3-step chain");
        assertCode(@"bad routine", ctx, pol, @"blocked", @"routine_blocked");

        // 13. Safety blocklist & validator
        NSArray<NSString *> *blockedInputs = @[
            @"respring", @"safemode", @"safe mode", @"ldrestart", @"userspace reboot", @"reboot", @"reboot now", @"shutdown", @"shutdown now",
            @"exec ls -la", @"root id", @"sudo whoami", @"lua print(1)",
            @"unlock 1234", @"screen capture", @"tap 100 200", @"gesture tap 100 200"
        ];
        for (NSString *bad in blockedInputs) {
            assertCode(bad, ctx, pol, @"blocked", [NSString stringWithFormat:@"blocked_%@", bad]);
        }

        NSString *reject = nil;
        check(!RCAssistantValidateRoutineTarget(@"dnd on; respring", NULL, &reject), @"validate_routine_rejects_respring", @"Should reject respring in routine");
        check(!RCAssistantValidateRoutineTarget(@"url javascript:alert(1)", NULL, &reject), @"validate_routine_rejects_js_url", @"Should reject non-http URL");
        check(RCAssistantValidateRoutineTarget(@"dnd on; brightness 20", NULL, &reject), @"validate_routine_allows_safe_chain", @"Should allow safe chain");

        // 14. Edge filler stripping, verb-anchor fallback, and comparative phrasing
        assertStepCmd(@"ok turn off the flashlight now", ctx, pol, @"flashlight off", @"filler_ok_now");
        assertStepCmd(@"alright turn on the flashlight please", ctx, pol, @"flashlight on", @"filler_alright_please");
        assertStepCmd(@"hey man, i'm done, turn off the flashlight real quick", ctx, pol, @"flashlight off", @"verb_anchor_chatter");
        assertStepCmd(@"now playing", ctx, pol, @"player info", @"now_playing_preserved");
        assertStepCmd(@"lower the flashlight light", ctx, pol, @"flashlight down", @"lower_flashlight_light");
        assertStepCmd(@"lower the flashlight", ctx, pol, @"flashlight down", @"lower_flashlight");
        assertStepCmd(@"turn down the flashlight brightness", ctx, pol, @"flashlight down", @"turn_down_flashlight_brightness");
        assertStepCmd(@"make the flashlight brighter", ctx, pol, @"flashlight up", @"make_flashlight_brighter");
        assertStepCmd(@"make the flashlight dimmer", ctx, pol, @"flashlight down", @"make_flashlight_dimmer");
        assertStepCmd(@"make the screen darker", ctx, pol, @"brightness down", @"make_screen_darker");
        assertStepCmd(@"make the volume louder", ctx, pol, @"vol up", @"make_volume_louder");

        // 15. Expanded navigation & control/notification center phrases
        assertStepCmd(@"homescreen", ctx, pol, @"home", @"homescreen");
        assertStepCmd(@"go to the homescreen", ctx, pol, @"home", @"go_to_the_homescreen");
        assertStepCmd(@"press home button", ctx, pol, @"home", @"press_home_button");
        assertStepCmd(@"press the home button", ctx, pol, @"home", @"press_the_home_button");
        assertStepCmd(@"open cc", ctx, pol, @"open control center", @"open_cc");
        assertStepCmd(@"cc", ctx, pol, @"open control center", @"bare_cc");
        assertStepCmd(@"open nc", ctx, pol, @"open notification center", @"open_nc");
        assertStepCmd(@"open switcher", ctx, pol, @"switcher", @"open_switcher");

        // 16. Universal questions, mode grammar, buttons, orientation, UI panels, autolock, watch, tweaks, camera
        assertStepCmd(@"what is the battery level", ctx, pol, @"battery status", @"q_battery_level");
        assertStepCmd(@"what is the battery state", ctx, pol, @"battery status", @"q_battery_state");
        assertStepCmd(@"what is the lock state", ctx, pol, @"is-locked", @"q_lock_state");
        assertStepCmd(@"is control center open", ctx, pol, @"control center status", @"q_cc_open");
        assertStepCmd(@"what orientation is the screen", ctx, pol, @"orientation status", @"q_orientation");
        assertStepCmd(@"is music playing", ctx, pol, @"player status", @"q_player_status");
        assertStepCmd(@"is carplay connected", ctx, pol, @"carplay status", @"q_carplay");
        assertStepCmd(@"is my watch charging", ctx, pol, @"watch charging", @"q_watch_charging");
        assertStepCmd(@"what is auto lock set to", ctx, pol, @"autolock status", @"q_autolock");

        assertStepCmd(@"make the phone in landscape", ctx, pol, @"orientation set landscape left", @"mode_landscape");
        assertStepCmd(@"put the phone in portrait", ctx, pol, @"orientation set portrait", @"mode_portrait");
        assertStepCmd(@"make the screen upside down", ctx, pol, @"orientation set portrait upside down", @"mode_upside_down");
        assertStepCmd(@"rotate the screen", ctx, pol, @"orientation rotate clockwise", @"rotate_screen");
        assertStepCmd(@"rotate screen counterclockwise", ctx, pol, @"orientation rotate counterclockwise", @"rotate_ccw");

        assertStepCmd(@"press power button", ctx, pol, @"button power", @"btn_power");
        assertStepCmd(@"hit the side button", ctx, pol, @"button power", @"btn_side");
        assertStepCmd(@"press volume up button", ctx, pol, @"button volup", @"btn_volup");
        assertStepCmd(@"press cancel button", ctx, pol, @"screen tap \"cancel\"", @"btn_cancel");
        assertStepCmd(@"tap cancel", ctx, pol, @"screen tap \"cancel\"", @"btn_tap_cancel");
        assertStepCmd(@"press back button", ctx, pol, @"screen tap \"back\"", @"btn_back_button");
        assertStepCmd(@"press subscribe button", ctx, pol, @"screen tap \"subscribe\"", @"press_subscribe_button");
        assertStepCmd(@"go back", ctx, pol, @"button back", @"btn_go_back");
        assertStepCmd(@"tap romain courtois", ctx, pol, @"screen tap \"romain courtois\"", @"tap_text_name");
        assertStepCmd(@"tap subscribe", ctx, pol, @"screen tap \"subscribe\"", @"tap_text_subscribe");
        assertStepCmd(@"tap the settings", ctx, pol, @"screen tap \"settings\"", @"tap_text_the_settings");
        assertStepCmd(@"tap home button", ctx, pol, @"home", @"tap_home_button");

        assertStepCmd(@"close control center", ctx, pol, @"close control center", @"close_cc_full");
        assertStepCmd(@"close cc", ctx, pol, @"close control center", @"close_cc_short");
        assertStepCmd(@"close notification center", ctx, pol, @"close notification center", @"close_nc");
        assertStepCmd(@"show dynamic island", ctx, pol, @"island", @"show_island");
        assertStepCmd(@"turn on reachability", ctx, pol, @"reachability on", @"reachability_on");

        assertStepCmd(@"put my phone in silent mode", ctx, pol, @"ringer silent", @"mode_silent");
        assertStepCmd(@"put the phone in airplane mode", ctx, pol, @"airplane on", @"mode_airplane");
        assertStepCmd(@"put my phone in work focus", ctx, pol, @"focus on Work", @"mode_focus_work");

        assertStepCmd(@"set auto lock to 5 minutes", ctx, pol, @"autolock 5m", @"autolock_5m");
        assertStepCmd(@"never auto lock", ctx, pol, @"autolock never", @"autolock_never");
        assertStepCmd(@"transfer music", ctx, pol, @"player transfer", @"player_transfer");
        assertStepCmd(@"pull music", ctx, pol, @"player pull", @"player_pull");
        assertStepCmd(@"next watch face", ctx, pol, @"watch face next", @"watch_face_next");
        assertStepCmd(@"switch watch face to modular", ctx, pol, @"watch face modular", @"watch_face_modular");
        assertStepCmd(@"turn on keep audio", ctx, pol, @"tweaks keep-audio on", @"tweaks_keep_audio_on");
        assertStepCmd(@"pause nfc scanner", ctx, pol, @"nfc scanner pause", @"nfc_pause");
        assertStepCmd(@"pause button triggers for 10 minutes", ctx, pol, @"button triggers pause 10", @"btn_triggers_pause_10");
        assertStepCmd(@"stop trigger bedtime", ctx, pol, @"stop trigger bedtime_routine", @"stop_trigger_bedtime");
        assertStepCmd(@"open portrait camera", ctx, pol, @"camera portrait", @"camera_portrait");
        assertStepCmd(@"haptics silent only", ctx, pol, @"haptics silent-only", @"haptics_silent_only");

        // Ensure blocked commands remain blocked even with new allowlist entries
        NSString *reject2 = nil;
        check(RCAssistantValidateCommand(@"safari clear-history all-time", NULL, NULL, &reject2), @"safari_clear_all_time_allowed", @"Should allow safari clear-history all-time");
        check(RCAssistantValidateCommand(@"safari clear-history today", NULL, NULL, &reject2), @"safari_clear_today_allowed", @"Should allow safari clear-history today");
        check(!RCAssistantValidateCommand(@"safari clear-history", NULL, NULL, &reject2), @"safari_clear_no_range_blocked", @"Should block safari clear-history without a range");
        check(!RCAssistantValidateCommand(@"safari clear-history bogus", NULL, NULL, &reject2), @"safari_clear_bogus_range_blocked", @"Should block unknown safari clear-history range");
        check(RCAssistantValidateCommand(@"safari close-tabs", NULL, NULL, &reject2), @"safari_close_tabs_allowed", @"Should allow safari close-tabs");
        check(!RCAssistantValidateCommand(@"type hello", NULL, NULL, &reject2), @"type_remains_blocked", @"Should keep type blocked");
        check(!RCAssistantValidateCommand(@"button badbtn", NULL, NULL, &reject2), @"bad_button_blocked", @"Should reject invalid button");
        check(RCAssistantValidateCommand(@"button back", NULL, NULL, &reject2), @"button_back_allowed", @"Should allow button back");
        check(RCAssistantValidateCommand(@"screen tap \"romain courtois\"", NULL, NULL, &reject2), @"screen_tap_allowed", @"Should allow screen tap commands");
        check(!RCAssistantValidateCommand(@"screen tap", NULL, NULL, &reject2), @"screen_tap_bare_blocked", @"Should block screen tap without text");
        check(!RCAssistantValidateCommand(@"screen capture", NULL, NULL, &reject2), @"screen_capture_still_blocked", @"Should keep other screen commands blocked");

        // Add-on play-by-name (Zefy / MusicRemote) & per-app volume (Mixer)
        assertTwoStepCmds(@"play jazz on spotify", ctx, pol, @"open com.spotify.client", @"zefy name any -- jazz", @"zefy_play_jazz");
        assertTwoStepCmds(@"play some jazz on spotify", ctx, pol, @"open com.spotify.client", @"zefy name any -- jazz", @"zefy_play_some_jazz");
        assertTwoStepCmds(@"play playlist chill vibes on spotify", ctx, pol, @"open com.spotify.client", @"zefy name playlist -- chill vibes", @"zefy_play_playlist");
        assertTwoStepCmds(@"play album kind of blue on spotify", ctx, pol, @"open com.spotify.client", @"zefy name album -- kind of blue", @"zefy_play_album");
        assertTwoStepCmds(@"play artist miles davis on spotify", ctx, pol, @"open com.spotify.client", @"zefy name artist -- miles davis", @"zefy_play_artist");
        assertTwoStepCmds(@"play liked songs on spotify", ctx, pol, @"open com.spotify.client", @"zefy liked songs", @"zefy_liked_songs");

        assertTwoStepCmds(@"play mile davis on music", ctx, pol, @"open com.apple.Music", @"music name any -- mile davis", @"music_play_any");
        assertTwoStepCmds(@"play artist miles davis on apple music", ctx, pol, @"open com.apple.Music", @"music name artist -- miles davis", @"music_play_artist");
        assertTwoStepCmds(@"play album kind of blue on music", ctx, pol, @"open com.apple.Music", @"music name album -- kind of blue", @"music_play_album");
        assertTwoStepCmds(@"play song so what on music", ctx, pol, @"open com.apple.Music", @"music name song -- so what", @"music_play_song");

        RCAssistantPlan *addonPlan = RCAssistantParse(@"play jazz on spotify", ctx, pol);
        check(addonPlan.ok && addonPlan.steps.count == 2 && !addonPlan.steps[0].runsOffMainThread && addonPlan.steps[1].runsOffMainThread,
              @"addon_runs_off_main_thread", @"Expected step[1].runsOffMainThread == YES");

        assertStepCmd(@"lower volume of youtube", ctx, pol, @"mixer volume down -- com.google.ios.youtube", @"mixer_lower_of_yt");
        assertStepCmd(@"lower the volume of yt", ctx, pol, @"mixer volume down -- com.google.ios.youtube", @"mixer_lower_the_of_yt");
        assertStepCmd(@"turn down spotify volume", ctx, pol, @"mixer volume down -- com.spotify.client", @"mixer_turn_down_spotify");
        assertStepCmd(@"raise youtube volume", ctx, pol, @"mixer volume up -- com.google.ios.youtube", @"mixer_raise_yt");
        assertStepCmd(@"turn up youtube", ctx, pol, @"mixer volume up -- com.google.ios.youtube", @"mixer_turn_up_yt");
        assertStepCmd(@"set volume of youtube to 50%", ctx, pol, @"mixer volume -- com.google.ios.youtube 50", @"mixer_set_yt_50");
        assertStepCmd(@"set spotify volume to 150%", ctx, pol, @"mixer volume -- com.spotify.client 150", @"mixer_set_spotify_150");
        assertStepCmd(@"mute youtube", ctx, pol, @"mixer volume mute -- com.google.ios.youtube", @"mixer_mute_yt");
        assertStepCmd(@"unmute youtube", ctx, pol, @"mixer volume unmute -- com.google.ios.youtube", @"mixer_unmute_yt");
        assertStepCmd(@"lower volume of web audio", ctx, pol, @"mixer volume down -- web", @"mixer_lower_web");
        assertStepCmd(@"lower volume spotify", ctx, pol, @"mixer volume down -- com.spotify.client", @"mixer_lower_volume_spotify_bare");
        assertStepCmd(@"raise volume youtube", ctx, pol, @"mixer volume up -- com.google.ios.youtube", @"mixer_raise_volume_yt_bare");
        assertStepCmd(@"lower volume spotify by 20%", ctx, pol, @"mixer volume -- com.spotify.client -20", @"mixer_lower_volume_spotify_by");
        assertStepCmd(@"set volume spotify to 40", ctx, pol, @"mixer volume -- com.spotify.client 40", @"mixer_set_volume_spotify_bare");
        assertStepCmd(@"what is volume spotify", ctx, pol, @"mixer volume -- com.spotify.client", @"mixer_query_volume_spotify_bare");
        assertStepCmd(@"volume 50 music", ctx, pol, @"mixer volume -- com.apple.Music 50", @"mixer_volume_val_music_bare");
        assertStepCmd(@"volume 75% youtube", ctx, pol, @"mixer volume -- com.google.ios.youtube 75", @"mixer_volume_val_youtube_bare");
        assertStepCmd(@"100% volume music", ctx, pol, @"mixer volume -- com.apple.Music 100", @"mixer_volume_pct_first_music");
        assertStepCmd(@"volumem 100% music", ctx, pol, @"mixer volume -- com.apple.Music 100", @"mixer_volume_typo_volumem");
        assertStepCmd(@"set 50 volume youtube", ctx, pol, @"mixer volume -- com.google.ios.youtube 50", @"mixer_volume_set_pct_first");
        assertStepCmd(@"volume 50 spotify", ctx, pol, @"mixer volume -- com.spotify.client 50", @"mixer_volume_val_spotify_bare");

        // Non-regressions for AirPlay, playback, and system volume
        assertStepCmd(@"play on bedroom speaker", ctx, pol, @"airplay connect Bedroom Speaker", @"nonreg_airplay_speaker");
        assertStepCmd(@"play on iphone", ctx, pol, @"airplay iphone", @"nonreg_airplay_iphone");
        assertStepCmd(@"play", ctx, pol, @"play", @"nonreg_play");
        assertStepCmd(@"play music", ctx, pol, @"mixer playback play -- com.apple.Music", @"nonreg_play_music_app");
        assertStepCmd(@"lower volume", ctx, pol, @"vol down", @"nonreg_vol_down");
        assertStepCmd(@"mute phone", ctx, pol, @"mute on", @"nonreg_mute_phone");
        assertStepCmd(@"set volume to 50%", ctx, pol, @"volume 50", @"nonreg_vol_50");

        // Missing add-ons should report addon_missing with matched = YES
        RCAssistantContext *noAddOnsCtx = makeTestContext(NULL, NULL, NULL, NULL, NULL, NULL);
        noAddOnsCtx.hasAddOnActionProvider = ^BOOL(NSString *addOnId, NSString *command) {
            (void)addOnId; (void)command;
            return NO;
        };
        noAddOnsCtx.addOnPhrasesProvider = nil;
        RCAssistantPlan *missZefy = RCAssistantParse(@"play jazz on spotify", noAddOnsCtx, pol);
        check(!missZefy.ok && missZefy.matched && [missZefy.code isEqualToString:@"addon_missing"],
              @"missing_zefy_addon", [NSString stringWithFormat:@"code=%@ matched=%d", missZefy.code, missZefy.matched]);
        RCAssistantPlan *missMusic = RCAssistantParse(@"play mile davis on music", noAddOnsCtx, pol);
        check(!missMusic.ok && missMusic.matched && [missMusic.code isEqualToString:@"addon_missing"],
              @"missing_music_addon", [NSString stringWithFormat:@"code=%@ matched=%d", missMusic.code, missMusic.matched]);
        RCAssistantPlan *missMixer = RCAssistantParse(@"lower volume of youtube", noAddOnsCtx, pol);
        check(!missMixer.ok && missMixer.matched && [missMixer.code isEqualToString:@"addon_missing"],
              @"missing_mixer_addon", [NSString stringWithFormat:@"code=%@ matched=%d", missMixer.code, missMixer.matched]);

        // Allowlist validation for new add-on commands
        check(RCAssistantValidateCommand(@"zefy name any -- jazz", NULL, NULL, NULL), @"allow_zefy_name", @"Should allow zefy name");
        check(RCAssistantValidateCommand(@"music name any -- mile davis", NULL, NULL, NULL), @"allow_music_name", @"Should allow music name");
        check(RCAssistantValidateCommand(@"mixer volume down -- com.google.ios.youtube", NULL, NULL, NULL), @"allow_mixer_volume", @"Should allow mixer volume");
        check(!RCAssistantValidateCommand(@"addons enable zefy", NULL, NULL, &reject2), @"block_addons_enable", @"Should block addons enable");
        check(!RCAssistantValidateCommand(@"addons root mixer on", NULL, NULL, &reject2), @"block_addons_root", @"Should block addons root");
        check(!RCAssistantValidateCommand(@"zefy name any -- foo\nrespring", NULL, NULL, &reject2), @"block_multiline_addon", @"Should block multiline addon command");

        // Add-on-declared assistant phrases (generic: entries come from the provider, no per-add-on parser code)
        assertStepCmd(@"move headphones here", ctx, pol, @"handoff connect", @"addon_phrase_move_here");
        assertStepCmd(@"move headphones to iphone", ctx, pol, @"handoff connect", @"addon_phrase_move_to_iphone");
        assertStepCmd(@"toggle cookbook", ctx, pol, @"cookbook switch", @"addon_phrase_cookbook_toggle");

        // {device} only matches the device it names: on iPhone, "to ipad" must not run handoff connect
        RCAssistantPlan *wrongDevice = RCAssistantParse(@"move headphones to ipad", ctx, pol);
        check(!(wrongDevice.ok && wrongDevice.steps.count && [wrongDevice.steps[0].command isEqualToString:@"handoff connect"]),
              @"addon_phrase_device_mismatch", [NSString stringWithFormat:@"steps=%@", wrongDevice.steps.count ? wrongDevice.steps[0].command : @"<none>"]);

        // Trailing {input} captures the rest of the clause for another device; an exact local
        // phrase listed first still wins when the named device is this one
        assertStepCmd(@"connect headphones to mac mini", ctx, pol, @"handoff summon -- mac mini", @"addon_phrase_capture_summon");
        assertStepCmd(@"turn on audio handoff", ctx, pol, @"handoff switch on", @"addon_phrase_switch_on");
        assertStepCmd(@"turn off audio handoff", ctx, pol, @"handoff switch off", @"addon_phrase_switch_off");
        assertStepCmd(@"connect headphones to iphone", ctx, pol, @"handoff connect", @"addon_phrase_local_beats_capture");

        // Middle/leading {input}, combined {device}+{input}, and winning over default music player fallback
        assertStepCmd(@"play relaxing vibes on stream", ctx, pol, @"xfinity tune -- relaxing vibes", @"addon_phrase_middle_input_play");
        assertStepCmd(@"play relaxing vibes on xfinity stream", ctx, pol, @"xfinity tune -- relaxing vibes", @"addon_phrase_middle_input_order");
        assertStepCmd(@"play relaxing vibes on stream on iphone", ctx, pol, @"xfinity tune -- relaxing vibes", @"addon_phrase_device_and_input_match");
        RCAssistantContext *emptyClientsCtx = makeTestContext(NULL, NULL, NULL, NULL, NULL, NULL);
        emptyClientsCtx.remoteClientsProvider = ^NSArray<NSDictionary<NSString *, id> *> * { return @[]; };
        assertStepCmd(@"watch relaxing vibes on iphone", emptyClientsCtx, pol, @"xfinity tune -- relaxing vibes", @"addon_phrase_device_and_input_match_exact");
        RCAssistantPlan *wrongDeviceInput = RCAssistantParse(@"watch relaxing vibes on ipad", emptyClientsCtx, pol);
        check(!(wrongDeviceInput.ok && wrongDeviceInput.steps.count &&
                [wrongDeviceInput.steps[0].command isEqualToString:@"xfinity tune -- relaxing vibes"]),
              @"addon_phrase_device_and_input_mismatch",
              [NSString stringWithFormat:@"ok=%d cmd=%@", wrongDeviceInput.ok, wrongDeviceInput.steps.count ? wrongDeviceInput.steps[0].command : @"<none>"]);
        assertStepCmd(@"play relaxing vibes on stream on ipad", ctx, pol, @"rc-run-sync 11111111-1111-1111-1111-111111111111 xfinity tune -- relaxing vibes", @"addon_phrase_middle_input_remote_device");
        assertStepCmd(@"relaxing vibes on xfinity", ctx, pol, @"xfinity tune -- relaxing vibes", @"addon_phrase_leading_input");
        assertTwoStepCmds(@"play jazz on spotify", ctx, pol, @"open com.spotify.client", @"zefy name any -- jazz", @"addon_phrase_spotify_still_wins");
        // Empty middle capture must not match
        RCAssistantPlan *emptyMiddle = RCAssistantParse(@"play on stream", ctx, pol);
        check(!(emptyMiddle.ok && emptyMiddle.steps.count && [emptyMiddle.steps[0].command hasPrefix:@"xfinity tune"]),
              @"addon_phrase_empty_middle_no_match",
              [NSString stringWithFormat:@"ok=%d cmd=%@", emptyMiddle.ok, emptyMiddle.steps.count ? emptyMiddle.steps[0].command : @"<none>"]);

        // On an iPad context the same phrase does match
        RCAssistantContext *ipadCtx = makeTestContext(NULL, NULL, NULL, NULL, NULL, NULL);
        ipadCtx.deviceKind = @"iPad";
        assertStepCmd(@"move headphones to ipad", ipadCtx, pol, @"handoff connect", @"addon_phrase_move_to_ipad_on_ipad");

        // Phrases work as one clause of a multi-step utterance, and run off the main thread like other add-on steps
        assertTwoStepCmds(@"move headphones here and lock phone", ctx, pol, @"handoff connect", @"lock", @"addon_phrase_chain");
        RCAssistantPlan *phrasePlan = RCAssistantParse(@"move headphones here", ctx, pol);
        check(phrasePlan.ok && phrasePlan.steps.count == 1 && phrasePlan.steps[0].runsOffMainThread,
              @"addon_phrase_off_main", @"Expected the add-on phrase step to run off the main thread");

        // Validation: an opted-in add-on action validates only while the host checker says so
        check(!RCAssistantValidateCommand(@"handoff connect", NULL, NULL, NULL), @"block_addon_phrase_no_checker", @"Without a checker, add-on commands stay blocked");
        RCAssistantSetAddOnAssistantActionChecker(^BOOL(NSString *cmd) { return [cmd isEqualToString:@"handoff connect"]; });
        check(RCAssistantValidateCommand(@"handoff connect", NULL, NULL, NULL), @"allow_addon_phrase_action", @"Should allow an action that declared assistant phrases");
        check(!RCAssistantValidateCommand(@"handoff bogus", NULL, NULL, NULL), @"block_addon_undeclared_action", @"Should block add-on actions that did not declare phrases");
        RCAssistantSetAddOnAssistantActionChecker(nil);

        // No phrases loaded (add-on absent or turned off): the phrase must not run the add-on action
        RCAssistantPlan *missPhrase = RCAssistantParse(@"move headphones here", noAddOnsCtx, pol);
        check(!(missPhrase.ok && missPhrase.steps.count && [missPhrase.steps[0].command isEqualToString:@"handoff connect"]),
              @"addon_phrase_missing", [NSString stringWithFormat:@"steps=%@", missPhrase.steps.count ? missPhrase.steps[0].command : @"<none>"]);

        // Default music player setting & bare "play <name>"
        assertStepCmd(@"set default music player to spotify", ctx, pol, @"assistant music-player spotify", @"set_default_spotify");
        assertStepCmd(@"set default music player to apple music", ctx, pol, @"assistant music-player music", @"set_default_music");
        assertStepCmd(@"use spotify as default music player", ctx, pol, @"assistant music-player spotify", @"use_spotify_default");
        assertStepCmd(@"what is the default music player", ctx, pol, @"assistant music-player", @"query_default_player");

        check(RCAssistantValidateCommand(@"assistant music-player spotify", NULL, NULL, NULL), @"allow_music_player_set", @"Should allow assistant music-player spotify");
        check(RCAssistantValidateCommand(@"assistant music-player", NULL, NULL, NULL), @"allow_music_player_query", @"Should allow assistant music-player");
        check(!RCAssistantValidateCommand(@"assistant allow-unlock on", NULL, NULL, &reject2), @"block_assistant_unlock", @"Should keep assistant allow-unlock blocked");
        check(!RCAssistantValidateCommand(@"assistant status", NULL, NULL, &reject2), @"block_assistant_status", @"Should keep assistant status blocked");

        // Auto mode with both zefy & music installed -> default_player_unset
        RCAssistantPlan *autoBothPlan = RCAssistantParse(@"play jazz", ctx, pol);
        check(!autoBothPlan.ok && autoBothPlan.matched && [autoBothPlan.code isEqualToString:@"default_player_unset"],
              @"auto_both_unset", [NSString stringWithFormat:@"code=%@ matched=%d", autoBothPlan.code, autoBothPlan.matched]);

        // Auto mode with only zefy installed -> routes to spotify
        RCAssistantContext *onlyZefyCtx = makeTestContext(NULL, NULL, NULL, NULL, NULL, NULL);
        onlyZefyCtx.hasAddOnActionProvider = ^BOOL(NSString *addOnId, NSString *command) {
            return [addOnId isEqualToString:@"zefy"] && [@[@"name", @"liked songs", @"random"] containsObject:command];
        };
        assertTwoStepCmds(@"play jazz", onlyZefyCtx, pol, @"open com.spotify.client", @"zefy name any -- jazz", @"auto_only_zefy");

        // Auto mode with only music installed -> routes to music
        RCAssistantContext *onlyMusicCtx = makeTestContext(NULL, NULL, NULL, NULL, NULL, NULL);
        onlyMusicCtx.hasAddOnActionProvider = ^BOOL(NSString *addOnId, NSString *command) {
            return [addOnId isEqualToString:@"music"] && [command isEqualToString:@"name"];
        };
        assertTwoStepCmds(@"play jazz", onlyMusicCtx, pol, @"open com.apple.Music", @"music name any -- jazz", @"auto_only_music");

        // Auto mode with neither installed -> addon_missing
        RCAssistantPlan *autoNonePlan = RCAssistantParse(@"play jazz", noAddOnsCtx, pol);
        check(!autoNonePlan.ok && autoNonePlan.matched && [autoNonePlan.code isEqualToString:@"addon_missing"],
              @"auto_none_missing", [NSString stringWithFormat:@"code=%@ matched=%d", autoNonePlan.code, autoNonePlan.matched]);

        // defaultMusicPlayer = spotify
        RCAssistantContext *spotifyCtx = makeTestContext(NULL, NULL, NULL, NULL, NULL, NULL);
        spotifyCtx.defaultMusicPlayer = @"spotify";
        assertTwoStepCmds(@"play jazz", spotifyCtx, pol, @"open com.spotify.client", @"zefy name any -- jazz", @"default_spotify_jazz");
        assertTwoStepCmds(@"play some jazz", spotifyCtx, pol, @"open com.spotify.client", @"zefy name any -- jazz", @"default_spotify_some_jazz");
        assertTwoStepCmds(@"play song so what", spotifyCtx, pol, @"open com.spotify.client", @"zefy name any -- so what", @"default_spotify_song");
        assertTwoStepCmds(@"play liked songs", spotifyCtx, pol, @"open com.spotify.client", @"zefy liked songs", @"default_spotify_liked");
        assertTwoStepCmds(@"play life on mars", spotifyCtx, pol, @"open com.spotify.client", @"zefy name any -- life on mars", @"default_spotify_life_on_mars");
        // Explicit override still wins over default
        assertTwoStepCmds(@"play mile davis on music", spotifyCtx, pol, @"open com.apple.Music", @"music name any -- mile davis", @"default_spotify_explicit_music");
        // Non-regressions with default set
        assertStepCmd(@"play", spotifyCtx, pol, @"play", @"default_spotify_nonreg_play");
        assertStepCmd(@"play music", spotifyCtx, pol, @"mixer playback play -- com.apple.Music", @"default_spotify_nonreg_play_music_app");
        assertStepCmd(@"play pause", spotifyCtx, pol, @"toggle", @"default_spotify_nonreg_playpause");
        assertStepCmd(@"play haptic", spotifyCtx, pol, @"haptic", @"default_spotify_nonreg_haptic");
        assertStepCmd(@"play on iphone", spotifyCtx, pol, @"airplay iphone", @"default_spotify_nonreg_airplay_iphone");
        assertStepCmd(@"play on bedroom speaker", spotifyCtx, pol, @"airplay connect Bedroom Speaker", @"default_spotify_nonreg_airplay_speaker");

        // defaultMusicPlayer = music
        RCAssistantContext *musicCtx = makeTestContext(NULL, NULL, NULL, NULL, NULL, NULL);
        musicCtx.defaultMusicPlayer = @"music";
        assertTwoStepCmds(@"play jazz", musicCtx, pol, @"open com.apple.Music", @"music name any -- jazz", @"default_music_jazz");
        assertTwoStepCmds(@"play mile davis", musicCtx, pol, @"open com.apple.Music", @"music name any -- mile davis", @"default_music_mile_davis");
        assertTwoStepCmds(@"play album kind of blue", musicCtx, pol, @"open com.apple.Music", @"music name album -- kind of blue", @"default_music_album");
        assertTwoStepCmds(@"play playlist chill", musicCtx, pol, @"open com.apple.Music", @"music name playlist -- chill", @"default_music_playlist");
        assertTwoStepCmds(@"play genre jazz", musicCtx, pol, @"open com.apple.Music", @"music name genre -- jazz", @"default_music_genre");
        assertTwoStepCmds(@"play some jazz music", musicCtx, pol, @"open com.apple.Music", @"music name any -- jazz", @"default_music_some_jazz_music");
        assertTwoStepCmds(@"play genre jazz on music", ctx, pol, @"open com.apple.Music", @"music name genre -- jazz", @"music_play_genre");
        assertTwoStepCmds(@"play playlist worldwide jazz on music", ctx, pol, @"open com.apple.Music", @"music name playlist -- worldwide jazz", @"music_play_playlist");
        assertTwoStepCmds(@"play rock music on music", ctx, pol, @"open com.apple.Music", @"music name any -- rock", @"music_play_rock_music");
        assertStepCmd(@"play music", musicCtx, pol, @"mixer playback play -- com.apple.Music", @"default_music_nonreg_play_music_app");

        // Per-app playback via Mixer
        assertStepCmd(@"pause youtube", ctx, pol, @"mixer playback pause -- com.google.ios.youtube", @"mixer_pb_pause_yt");
        assertStepCmd(@"pause yt", ctx, pol, @"mixer playback pause -- com.google.ios.youtube", @"mixer_pb_pause_yt_alias");
        assertStepCmd(@"pause playback in spotify", ctx, pol, @"mixer playback pause -- com.spotify.client", @"mixer_pb_pause_in_spotify");
        assertStepCmd(@"resume youtube", ctx, pol, @"mixer playback play -- com.google.ios.youtube", @"mixer_pb_resume_yt");
        assertStepCmd(@"unpause youtube", ctx, pol, @"mixer playback play -- com.google.ios.youtube", @"mixer_pb_unpause_yt");
        assertStepCmd(@"play youtube", ctx, pol, @"mixer playback play -- com.google.ios.youtube", @"mixer_pb_play_yt");
        assertStepCmd(@"play spotify", spotifyCtx, pol, @"mixer playback play -- com.spotify.client", @"mixer_pb_play_spotify_over_default");
        assertStepCmd(@"toggle youtube playback", ctx, pol, @"mixer playback toggle -- com.google.ios.youtube", @"mixer_pb_toggle_yt");
        assertStepCmd(@"play pause youtube", ctx, pol, @"mixer playback toggle -- com.google.ios.youtube", @"mixer_pb_playpause_yt");
        assertStepCmd(@"next track on spotify", ctx, pol, @"mixer playback next -- com.spotify.client", @"mixer_pb_next_spotify");
        assertStepCmd(@"skip song in spotify", ctx, pol, @"mixer playback next -- com.spotify.client", @"mixer_pb_skip_spotify");
        assertStepCmd(@"next track music", ctx, pol, @"mixer playback next -- com.apple.Music", @"mixer_pb_next_track_music_app");
        assertStepCmd(@"next music", ctx, pol, @"mixer playback next -- com.apple.Music", @"mixer_pb_next_music_app");
        assertStepCmd(@"next track spotify", ctx, pol, @"mixer playback next -- com.spotify.client", @"mixer_pb_next_track_spotify_bare");
        assertStepCmd(@"next spotify", ctx, pol, @"mixer playback next -- com.spotify.client", @"mixer_pb_next_spotify_bare");
        assertStepCmd(@"previous music", ctx, pol, @"mixer playback previous -- com.apple.Music", @"mixer_pb_prev_music_app");
        assertStepCmd(@"previous track on youtube", ctx, pol, @"mixer playback previous -- com.google.ios.youtube", @"mixer_pb_prev_yt");
        assertStepCmd(@"prev video on yt", ctx, pol, @"mixer playback previous -- com.google.ios.youtube", @"mixer_pb_prev_yt_short");
        assertStepCmd(@"pause web audio", ctx, pol, @"mixer playback pause -- web", @"mixer_pb_pause_web");
        // The Music app by name, where bare "music" stays the system transport
        assertStepCmd(@"pause playback on music", ctx, pol, @"mixer playback pause -- com.apple.Music", @"mixer_pb_pause_on_music");
        assertStepCmd(@"pause audio in music", ctx, pol, @"mixer playback pause -- com.apple.Music", @"mixer_pb_pause_audio_in_music");
        assertStepCmd(@"pause the music app", ctx, pol, @"mixer playback pause -- com.apple.Music", @"mixer_pb_pause_music_app");
        assertStepCmd(@"pause playback on apple music", ctx, pol, @"mixer playback pause -- com.apple.Music", @"mixer_pb_pause_apple_music");
        assertStepCmd(@"open apple music", ctx, pol, @"open com.apple.Music", @"apple_music_alias_opens_music");
        assertStepCmd(@"pause on spotify", ctx, pol, @"mixer playback pause -- com.spotify.client", @"mixer_pb_pause_on_spotify");
        assertStepCmd(@"pause on apple music", ctx, pol, @"mixer playback pause -- com.apple.Music", @"mixer_pb_pause_on_apple_music");
        assertStepCmd(@"resume on music", ctx, pol, @"mixer playback play -- com.apple.Music", @"mixer_pb_resume_on_music");
        assertStepCmd(@"toggle spotify", ctx, pol, @"mixer playback toggle -- com.spotify.client", @"mixer_pb_toggle_spotify");
        assertStepCmd(@"toggle on spotify", ctx, pol, @"mixer playback toggle -- com.spotify.client", @"mixer_pb_toggle_on_spotify");
        assertStepCmd(@"toggle music", ctx, pol, @"mixer playback toggle -- com.apple.Music", @"mixer_pb_toggle_music_app");
        assertStepCmd(@"play on spotify", ctx, pol, @"mixer playback play -- com.spotify.client", @"mixer_pb_play_on_spotify");
        assertStepCmd(@"next on music", ctx, pol, @"mixer playback next -- com.apple.Music", @"mixer_pb_next_on_music");
        assertStepCmd(@"play on iphone", ctx, pol, @"airplay iphone", @"mixer_pb_play_on_iphone_stays_airplay");
        assertStepCmd(@"play on bedroom speaker", ctx, pol, @"airplay connect Bedroom Speaker", @"mixer_pb_play_on_speaker_stays_airplay");
        assertStepCmd(@"resume music app", ctx, pol, @"mixer playback play -- com.apple.Music", @"mixer_pb_resume_music_app");
        assertStepCmd(@"next track on music", ctx, pol, @"mixer playback next -- com.apple.Music", @"mixer_pb_next_on_music");
        assertStepCmd(@"pause music", ctx, pol, @"mixer playback pause -- com.apple.Music", @"mixer_pb_pause_music_app");

        // Without Mixer the bare music words stay the plain transport
        assertStepCmd(@"pause music", noAddOnsCtx, pol, @"pause", @"no_mixer_pause_music_system");
        assertStepCmd(@"next music", noAddOnsCtx, pol, @"next", @"no_mixer_next_music_system");
        assertStepCmd(@"play music", noAddOnsCtx, pol, @"play", @"no_mixer_play_music_system");

        RCAssistantPlan *missMixerPb = RCAssistantParse(@"pause youtube", noAddOnsCtx, pol);
        check(!missMixerPb.ok && missMixerPb.matched && [missMixerPb.code isEqualToString:@"addon_missing"],
              @"missing_mixer_pb_addon", [NSString stringWithFormat:@"code=%@ matched=%d", missMixerPb.code, missMixerPb.matched]);

        // Non-regressions for system playback, timers, NFC, watch face, default music player
        assertStepCmd(@"pause", ctx, pol, @"pause", @"nonreg_pb_pause");
        assertStepCmd(@"pause music", ctx, pol, @"mixer playback pause -- com.apple.Music", @"nonreg_pb_pause_music_app");
        assertStepCmd(@"pause timer", ctx, pol, @"timer pause", @"nonreg_pb_pause_timer");
        assertStepCmd(@"resume timer", ctx, pol, @"timer resume", @"nonreg_pb_resume_timer");
        assertStepCmd(@"pause nfc scanner", ctx, pol, @"nfc scanner pause", @"nonreg_pb_pause_nfc");
        assertStepCmd(@"next watch face", ctx, pol, @"watch face next", @"nonreg_pb_next_watch_face");

        // Bare "<query> on spotify|music" & expanded like/queue/skip phrasing
        assertTwoStepCmds(@"discover weekly on spotify", ctx, pol, @"open com.spotify.client", @"zefy name any -- discover weekly", @"bare_discover_weekly_spotify");
        assertTwoStepCmds(@"miles davis on music", ctx, pol, @"open com.apple.Music", @"music name any -- miles davis", @"bare_miles_davis_music");
        assertStepCmd(@"like the song", ctx, pol, @"player like", @"like_the_song");
        assertStepCmd(@"love the track", ctx, pol, @"player like", @"love_the_track");
        RCAssistantPlan *likePlan = RCAssistantParse(@"like the song", ctx, pol);
        check(likePlan.ok && likePlan.steps.count == 1 && likePlan.steps[0].runsOffMainThread,
              @"like_runs_off_main", @"Expected player like to set runsOffMainThread == YES");
        assertStepCmd(@"queue the album", ctx, pol, @"player queue album", @"queue_the_album");
        assertStepCmd(@"queue the artist", ctx, pol, @"player queue artist", @"queue_the_artist");
        assertStepCmd(@"skip this song", ctx, pol, @"next", @"skip_this_song");
        assertStepCmd(@"lower volume on spotify", ctx, pol, @"mixer volume down -- com.spotify.client", @"nonreg_lower_vol_on_spotify");

        // Spotify & Music extra voice commands
        assertStepCmd(@"spotify radio", ctx, pol, @"zefy radio", @"spotify_radio_bare");
        assertStepCmd(@"start spotify radio", ctx, pol, @"zefy radio", @"spotify_radio_start");
        assertStepCmd(@"play radio on spotify", ctx, pol, @"zefy radio", @"spotify_radio_on");

        assertStepCmd(@"set spotify sleep timer to 30 minutes", ctx, pol, @"zefy sleep 30", @"spotify_sleep_30");
        assertStepCmd(@"set spotify sleep timer to 1 hour", ctx, pol, @"zefy sleep 60", @"spotify_sleep_1h");
        assertStepCmd(@"set spotify sleep timer to 1 hour and 30 minutes", ctx, pol, @"zefy sleep 90", @"spotify_sleep_1h30m");
        assertStepCmd(@"turn off spotify sleep timer", ctx, pol, @"zefy sleep off", @"spotify_sleep_off");
        assertStepCmd(@"spotify sleep timer status", ctx, pol, @"zefy sleep status", @"spotify_sleep_status");
        assertCode(@"set spotify sleep timer to 22 minutes", ctx, pol, @"invalid_argument", @"spotify_sleep_invalid_22");

        assertStepCmd(@"what's playing on spotify", ctx, pol, @"zefy status", @"spotify_whats_playing");
        assertStepCmd(@"spotify status", ctx, pol, @"zefy status", @"spotify_status");
        assertStepCmd(@"check spotify", ctx, pol, @"zefy status", @"spotify_check");

        assertStepCmd(@"spotify shuffle", ctx, pol, @"zefy shuffle toggle", @"spotify_shuffle_toggle");
        assertStepCmd(@"turn on spotify shuffle", ctx, pol, @"zefy shuffle on", @"spotify_shuffle_on");
        assertStepCmd(@"turn off spotify shuffle", ctx, pol, @"zefy shuffle off", @"spotify_shuffle_off");

        assertStepCmd(@"spotify repeat track", ctx, pol, @"zefy repeat track", @"spotify_repeat_track");
        assertStepCmd(@"spotify repeat playlist", ctx, pol, @"zefy repeat playlist", @"spotify_repeat_playlist");
        assertStepCmd(@"turn off spotify repeat", ctx, pol, @"zefy repeat off", @"spotify_repeat_off");

        assertStepCmd(@"like this song on spotify", ctx, pol, @"zefy like like", @"spotify_like_song");
        assertStepCmd(@"unlike the track on spotify", ctx, pol, @"zefy like unlike", @"spotify_unlike_track");
        assertStepCmd(@"open album on spotify", ctx, pol, @"zefy album open", @"spotify_open_album");
        assertStepCmd(@"queue this artist on spotify", ctx, pol, @"zefy artist queue", @"spotify_queue_artist");
        assertStepCmd(@"play artist next on spotify", ctx, pol, @"zefy artist queue", @"spotify_play_artist_next");

        assertTwoStepCmds(@"play random album on spotify", ctx, pol, @"open com.spotify.client", @"zefy random album", @"spotify_play_random_album");
        assertTwoStepCmds(@"play a random album on spotify", ctx, pol, @"open com.spotify.client", @"zefy random album", @"spotify_play_a_random_album");
        assertTwoStepCmds(@"spotify random playlist", ctx, pol, @"open com.spotify.client", @"zefy random library", @"spotify_random_playlist");
        assertTwoStepCmds(@"random on spotify", ctx, pol, @"open com.spotify.client", @"zefy random recent", @"spotify_random_bare");

        assertStepCmd(@"queue album on music", ctx, pol, @"music queue album", @"music_queue_album");
        assertStepCmd(@"queue album music", ctx, pol, @"music queue album", @"music_queue_album_bare");
        assertStepCmd(@"music queue album", ctx, pol, @"music queue album", @"music_queue_album_prefix");
        assertStepCmd(@"queue artist spotify", ctx, pol, @"zefy artist queue", @"spotify_queue_artist_bare");
        assertStepCmd(@"play artist next on apple music", ctx, pol, @"music queue artist", @"music_play_artist_next");
        assertStepCmd(@"append artist to queue on apple music", ctx, pol, @"music append artist", @"music_append_artist");
        assertStepCmd(@"love this song on music", ctx, pol, @"music love", @"music_love_song");

        // runsOffMainThread & addon_missing & allowlist validation
        RCAssistantPlan *radioPlan = RCAssistantParse(@"start spotify radio", ctx, pol);
        check(radioPlan.ok && radioPlan.steps.count == 1 && radioPlan.steps[0].runsOffMainThread,
              @"spotify_radio_off_main", @"Expected zefy radio to set runsOffMainThread == YES");
        RCAssistantPlan *musicQueuePlan = RCAssistantParse(@"queue album on music", ctx, pol);
        check(musicQueuePlan.ok && musicQueuePlan.steps.count == 1 && musicQueuePlan.steps[0].runsOffMainThread,
              @"music_queue_off_main", @"Expected music queue album to set runsOffMainThread == YES");
        assertCode(@"start spotify radio", noAddOnsCtx, pol, @"addon_missing", @"missing_zefy_radio");
        assertCode(@"queue album on music", noAddOnsCtx, pol, @"addon_missing", @"missing_music_queue");

        check(RCAssistantValidateCommand(@"zefy status", NULL, NULL, NULL), @"allow_zefy_status", @"Allow zefy status");
        check(RCAssistantValidateCommand(@"zefy sleep 30", NULL, NULL, NULL), @"allow_zefy_sleep", @"Allow zefy sleep 30");
        check(RCAssistantValidateCommand(@"zefy shuffle on", NULL, NULL, NULL), @"allow_zefy_shuffle", @"Allow zefy shuffle on");
        check(RCAssistantValidateCommand(@"zefy repeat track", NULL, NULL, NULL), @"allow_zefy_repeat", @"Allow zefy repeat track");
        check(RCAssistantValidateCommand(@"zefy like like", NULL, NULL, NULL), @"allow_zefy_like", @"Allow zefy like like");
        check(RCAssistantValidateCommand(@"zefy album open", NULL, NULL, NULL), @"allow_zefy_album", @"Allow zefy album open");
        check(RCAssistantValidateCommand(@"zefy artist queue", NULL, NULL, NULL), @"allow_zefy_artist", @"Allow zefy artist queue");
        check(RCAssistantValidateCommand(@"music queue album", NULL, NULL, NULL), @"allow_music_queue", @"Allow music queue album");
        check(RCAssistantValidateCommand(@"music append artist", NULL, NULL, NULL), @"allow_music_append", @"Allow music append artist");
        check(RCAssistantValidateCommand(@"music love", NULL, NULL, NULL), @"allow_music_love", @"Allow music love");

        // Non-regressions
        assertStepCmd(@"set a timer for 30 minutes", ctx, pol, @"timer 30m", @"nonreg_timer_30m");
        assertStepCmd(@"set auto lock to 5 minutes", ctx, pol, @"autolock 5m", @"nonreg_autolock_5m");
        assertStepCmd(@"what's playing", ctx, pol, @"player info", @"nonreg_whats_playing");
        assertStepCmd(@"like this song", ctx, pol, @"player like", @"nonreg_like_this_song");

        // Mixer volume polish: custom relative deltas & single-app volume queries
        assertStepCmd(@"lower youtube volume by 20%", ctx, pol, @"mixer volume -- com.google.ios.youtube -20", @"mixer_lower_yt_by_20pct");
        assertStepCmd(@"lower the volume of youtube by 15", ctx, pol, @"mixer volume -- com.google.ios.youtube -15", @"mixer_lower_vol_of_yt_by_15");
        assertStepCmd(@"raise spotify volume by 25%", ctx, pol, @"mixer volume -- com.spotify.client +25", @"mixer_raise_spotify_by_25pct");
        assertStepCmd(@"increase volume of yt by 10%", ctx, pol, @"mixer volume -- com.google.ios.youtube +10", @"mixer_increase_vol_yt_by_10");
        assertStepCmd(@"turn youtube down by 10%", ctx, pol, @"mixer volume -- com.google.ios.youtube -10", @"mixer_turn_yt_down_by_10");
        assertStepCmd(@"turn spotify volume up by 30%", ctx, pol, @"mixer volume -- com.spotify.client +30", @"mixer_turn_spotify_up_by_30");

        assertStepCmd(@"what is youtube's volume", ctx, pol, @"mixer volume -- com.google.ios.youtube", @"mixer_query_youtubes_vol");
        assertStepCmd(@"what's youtube's volume", ctx, pol, @"mixer volume -- com.google.ios.youtube", @"mixer_query_whats_youtubes_vol");
        assertStepCmd(@"what is the volume of youtube", ctx, pol, @"mixer volume -- com.google.ios.youtube", @"mixer_query_vol_of_youtube");
        assertStepCmd(@"check spotify volume", ctx, pol, @"mixer volume -- com.spotify.client", @"mixer_query_check_spotify");
        assertStepCmd(@"youtube volume status", ctx, pol, @"mixer volume -- com.google.ios.youtube", @"mixer_query_yt_status");
        assertStepCmd(@"what is web audio volume", ctx, pol, @"mixer volume -- web", @"mixer_query_web_audio");

        RCAssistantPlan *mixerDeltaPlan = RCAssistantParse(@"lower youtube volume by 20%", ctx, pol);
        check(mixerDeltaPlan.ok && mixerDeltaPlan.steps.count == 1 && mixerDeltaPlan.steps[0].runsOffMainThread,
              @"mixer_delta_off_main", @"Expected mixer volume delta to set runsOffMainThread == YES");
        RCAssistantPlan *mixerQueryOffMain = RCAssistantParse(@"what is youtube's volume", ctx, pol);
        check(mixerQueryOffMain.ok && mixerQueryOffMain.steps.count == 1 && mixerQueryOffMain.steps[0].runsOffMainThread,
              @"mixer_query_off_main", @"Expected mixer volume query to set runsOffMainThread == YES");
        assertCode(@"lower youtube volume by 20%", noAddOnsCtx, pol, @"addon_missing", @"missing_mixer_delta");
        assertCode(@"what is youtube's volume", noAddOnsCtx, pol, @"addon_missing", @"missing_mixer_query");

        // Mixer polish non-regressions
        assertStepCmd(@"what is the volume", ctx, pol, @"volume", @"nonreg_sys_what_is_volume");
        assertStepCmd(@"what is my volume", ctx, pol, @"volume", @"nonreg_sys_what_is_my_volume");
        assertStepCmd(@"lower volume", ctx, pol, @"vol down", @"nonreg_sys_lower_volume");
        RCAssistantPlan *nonMixerBrightness = RCAssistantParse(@"turn brightness down by 20%", ctx, pol);
        check(!(nonMixerBrightness.ok && nonMixerBrightness.steps.count > 0 &&
                [nonMixerBrightness.steps[0].command hasPrefix:@"mixer "]),
              @"nonreg_brightness_not_mixer", @"turn brightness down by 20%% must not route to mixer");

        // Unlike / dislike / unlove song phrases
        assertStepCmd(@"unlike the song", ctx, pol, @"player unlike", @"unlike_the_song");
        assertStepCmd(@"dislike the song", ctx, pol, @"player unlike", @"dislike_the_song");
        assertStepCmd(@"unlike this song", ctx, pol, @"player unlike", @"unlike_this_song");
        assertStepCmd(@"dislike this track", ctx, pol, @"player unlike", @"dislike_this_track");
        assertStepCmd(@"unlike", ctx, pol, @"player unlike", @"unlike_bare");
        assertStepCmd(@"dislike", ctx, pol, @"player unlike", @"dislike_bare");
        assertStepCmd(@"unlove the song", ctx, pol, @"player unlike", @"unlove_the_song");
        RCAssistantPlan *unlikePlan = RCAssistantParse(@"unlike the song", ctx, pol);
        check(unlikePlan.ok && unlikePlan.steps.count == 1 && unlikePlan.steps[0].runsOffMainThread,
              @"unlike_runs_off_main", @"Expected player unlike to set runsOffMainThread == YES");

        assertStepCmd(@"dislike this song on spotify", ctx, pol, @"zefy like unlike", @"spotify_dislike_song");
        assertStepCmd(@"spotify dislike", ctx, pol, @"zefy like unlike", @"spotify_dislike_bare");
        assertStepCmd(@"unlike this song on music", ctx, pol, @"music love", @"music_unlike_song");
        assertStepCmd(@"dislike the track on apple music", ctx, pol, @"music love", @"music_dislike_track");

        check(RCAssistantValidateCommand(@"player unlike", NULL, NULL, NULL), @"allow_player_unlike", @"Should allow player unlike");
        check(RCAssistantValidateCommand(@"player dislike", NULL, NULL, NULL), @"allow_player_dislike", @"Should allow player dislike");
        check(RCAssistantValidateCommand(@"player unlove", NULL, NULL, NULL), @"allow_player_unlove", @"Should allow player unlove");

        // Bare app / web clip opens & strict non-fragment checks
        assertStepCmd(@"spotify", ctx, pol, @"open com.spotify.client", @"bare_app_spotify");
        assertStepCmd(@"youtube", ctx, pol, @"open com.google.ios.youtube", @"bare_app_youtube");
        assertStepCmd(@"yt", ctx, pol, @"open com.google.ios.youtube", @"bare_app_yt");
        assertStepCmd(@"podcast this", ctx, pol, @"open com.saihgupr.podcastthis", @"bare_app_podcast_this");
        assertStepCmd(@"podcastthis", ctx, pol, @"open com.saihgupr.podcastthis", @"bare_app_podcastthis");
        assertStepCmd(@"frigate events", ctx, pol, @"url http://192.168.1.10:5000/events", @"bare_webclip_frigate_events");
        assertStepCmd(@"music", ctx, pol, @"open com.apple.Music", @"bare_app_music");

        RCAssistantContext *emptyAppsCtx = makeTestContext(NULL, NULL, NULL, NULL, NULL, NULL);
        emptyAppsCtx.appsProvider = ^NSArray<NSDictionary<NSString *, id> *> * { return @[]; };
        assertStepCmd(@"spotify", emptyAppsCtx, pol, @"open spotify", @"bare_app_empty_apps_scheme_fallback");

        assertCode(@"you", ctx, pol, @"no_match", @"bare_app_reject_prefix_you");
        assertCode(@"musi", ctx, pol, @"no_match", @"bare_app_reject_prefix_musi");
        assertCode(@"spot", ctx, pol, @"no_match", @"bare_app_reject_prefix_spot");
        assertCode(@"spotfy", ctx, pol, @"no_match", @"bare_app_reject_typo_spotfy");
        assertCode(@"client", ctx, pol, @"no_match", @"bare_app_reject_bundle_tail_client");
        assertCode(@"the spotify", ctx, pol, @"no_match", @"bare_app_reject_the_spotify");
        assertCode(@"my settings", ctx, pol, @"no_match", @"bare_app_reject_my_settings");
        assertStepCmd(@"desk lamp", ctx, pol, @"trigger desk_lamp", @"nonreg_bare_trigger_desk_lamp");
        assertStepCmd(@"open spotfy", ctx, pol, @"open com.spotify.client", @"nonreg_open_typo_spotify");

        // Remote RC device targeting: a named client runs the parsed command there via rc-run
        NSString *ipadId = @"11111111-1111-1111-1111-111111111111";
        NSString *deskId = @"22222222-2222-2222-2222-222222222222";
        assertStepCmd(@"lower the volume of ipad", ctx, pol, [NSString stringWithFormat:@"rc-run-sync %@ vol down", ipadId], @"remote_lower_volume_of_ipad");
        assertStepCmd(@"lower the volume of the ipad", ctx, pol, [NSString stringWithFormat:@"rc-run-sync %@ vol down", ipadId], @"remote_lower_volume_of_the_ipad");
        assertStepCmd(@"set volume to 50 on the ipad", ctx, pol, [NSString stringWithFormat:@"rc-run-sync %@ volume 50", ipadId], @"remote_set_volume_on_ipad");
        assertStepCmd(@"set ipad volume to 50", ctx, pol, [NSString stringWithFormat:@"rc-run-sync %@ volume 50", ipadId], @"remote_set_ipad_volume_50");
        assertStepCmd(@"lock the ipad", ctx, pol, [NSString stringWithFormat:@"rc-run-sync %@ lock", ipadId], @"remote_lock_ipad");
        assertStepCmd(@"wake ipad", ctx, pol, [NSString stringWithFormat:@"rc-run-sync %@ unlock", ipadId], @"remote_wake_ipad");
        assertStepCmd(@"pause music on ipad", ctx, pol, [NSString stringWithFormat:@"rc-run-sync %@ mixer playback pause -- com.apple.Music", ipadId], @"remote_pause_music_on_ipad");
        assertStepCmd(@"turn on flashlight on ipad", ctx, pol, [NSString stringWithFormat:@"rc-run-sync %@ flashlight on", ipadId], @"remote_flashlight_on_ipad");
        assertStepCmd(@"lower the volume of desk", ctx, pol, [NSString stringWithFormat:@"rc-run-sync %@ vol down", deskId], @"remote_custom_name_desk");
        assertStepCmd(@"transfer playback to ipad", ctx, pol, [NSString stringWithFormat:@"player transfer --to %@", ipadId], @"remote_transfer_to_ipad");
        assertStepCmd(@"pull playback from ipad", ctx, pol, [NSString stringWithFormat:@"player pull --from %@", ipadId], @"remote_pull_from_ipad");

        RCAssistantPlan *remotePlan = RCAssistantParse(@"lower the volume of ipad", ctx, pol);
        check(remotePlan.ok && remotePlan.steps.count == 1 && remotePlan.steps[0].runsOffMainThread &&
              !remotePlan.steps[0].isQuery && [remotePlan.steps[0].matchedTarget isEqualToString:@"iPad"] &&
              [remotePlan.steps[0].summary containsString:@"iPad"],
              @"remote_step_flags",
              [NSString stringWithFormat:@"steps=%lu matchedTarget=%@ summary=%@", (unsigned long)remotePlan.steps.count,
               remotePlan.steps.count ? remotePlan.steps[0].matchedTarget : @"<none>",
               remotePlan.steps.count ? remotePlan.steps[0].summary : @"<none>"]);
        RCAssistantPlan *remoteQuery = RCAssistantParse(@"what is the volume on ipad", ctx, pol);
        check(remoteQuery.ok && remoteQuery.steps.count == 1 &&
              [remoteQuery.steps[0].command isEqualToString:[NSString stringWithFormat:@"rc-run-sync %@ volume", ipadId]] &&
              !remoteQuery.steps[0].isQuery,
              @"remote_query_is_action",
              [NSString stringWithFormat:@"cmd=%@", remoteQuery.steps.count ? remoteQuery.steps[0].command : @"<none>"]);
        RCAssistantPlan *remoteCompound = RCAssistantParse(@"lower the volume of ipad and lock phone", ctx, pol);
        check(remoteCompound.ok && remoteCompound.steps.count == 2 &&
              [remoteCompound.steps[0].command isEqualToString:[NSString stringWithFormat:@"rc-run-sync %@ vol down", ipadId]] &&
              [remoteCompound.steps[1].command isEqualToString:@"lock"],
              @"remote_compound_mixed_local",
              [NSString stringWithFormat:@"count=%lu s0=%@ s1=%@", (unsigned long)remoteCompound.steps.count,
               remoteCompound.steps.count > 0 ? remoteCompound.steps[0].command : @"<none>",
               remoteCompound.steps.count > 1 ? remoteCompound.steps[1].command : @"<none>"]);

        // Two-step remote plans keep their order: open first, then the command that needs it.
        // Steps use rc-run-sync so each waits for the other device to answer before the next sends.
        RCAssistantContext *musicRemoteCtx = makeTestContext(NULL, NULL, NULL, NULL, NULL, NULL);
        musicRemoteCtx.defaultMusicPlayer = @"music";
        RCAssistantPlan *remoteJazz = RCAssistantParse(@"play jazz on ipad", musicRemoteCtx, pol);
        check(remoteJazz.ok && remoteJazz.steps.count == 2 &&
              [remoteJazz.steps[0].command isEqualToString:[NSString stringWithFormat:@"rc-run-sync %@ open com.apple.Music", ipadId]] &&
              [remoteJazz.steps[1].command isEqualToString:[NSString stringWithFormat:@"rc-run-sync %@ music name any -- jazz", ipadId]],
              @"remote_play_jazz_on_ipad_two_steps",
              [NSString stringWithFormat:@"ok=%d count=%lu s0=%@ s1=%@", remoteJazz.ok, (unsigned long)remoteJazz.steps.count,
               remoteJazz.steps.count > 0 ? remoteJazz.steps[0].command : @"<none>",
               remoteJazz.steps.count > 1 ? remoteJazz.steps[1].command : @"<none>"]);

        // Non-regressions with clients set up: this device's own generic words stay local
        assertStepCmd(@"lock iphone", ctx, pol, @"lock", @"remote_nonreg_lock_self_iphone");
        assertStepCmd(@"play on iphone", ctx, pol, @"airplay iphone", @"remote_nonreg_airplay_self");
        assertStepCmd(@"lower volume", ctx, pol, @"vol down", @"remote_nonreg_lower_volume_self");
        // The audio output destination runs on the device named
        assertStepCmd(@"set playback to device on ipad", ctx, pol,
                      [NSString stringWithFormat:@"rc-run-sync %@ airplay iphone", ipadId], @"remote_audio_out_own_speaker");
        assertStepCmd(@"switch audio to bedroom speaker on ipad", ctx, pol,
                      [NSString stringWithFormat:@"rc-run-sync %@ airplay connect Bedroom Speaker", ipadId], @"remote_audio_out_airplay");

        // Safety: inner command must pass the same allowlist. Unlocking the other
        // device is allowed: it keeps its unlock/token flags for the target to enforce.
        assertCode(@"respring ipad", ctx, pol, @"blocked", @"remote_respring_blocked");
        assertStepCmd(@"unlock ipad", ctx, pol, [NSString stringWithFormat:@"rc-run-sync %@ unlock saved", ipadId], @"remote_unlock_ipad");
        RCAssistantPlan *remoteUnlock = RCAssistantParse(@"unlock ipad", ctx, pol);
        check(remoteUnlock.ok && remoteUnlock.steps.count == 1 && remoteUnlock.steps[0].requiresUnlockOptIn && remoteUnlock.steps[0].requiresToken,
              @"remote_unlock_flags",
              [NSString stringWithFormat:@"ok=%d unlockOptIn=%d token=%d", remoteUnlock.ok,
               remoteUnlock.steps.count ? remoteUnlock.steps[0].requiresUnlockOptIn : -1,
               remoteUnlock.steps.count ? remoteUnlock.steps[0].requiresToken : -1]);
        check(RCAssistantValidateCommand([NSString stringWithFormat:@"rc-run-sync %@ vol down", ipadId], NULL, NULL, NULL), @"remote_validate_allows_safe_inner", @"Should allow rc-run-sync vol down");
        check(RCAssistantValidateCommand([NSString stringWithFormat:@"rc-run %@ vol down", ipadId], NULL, NULL, NULL), @"remote_validate_allows_async_inner", @"Should allow rc-run vol down");
        check(!RCAssistantValidateCommand([NSString stringWithFormat:@"rc-run-sync %@ respring", ipadId], NULL, NULL, &reject2), @"remote_validate_blocks_respring", @"Should block rc-run respring");
        check(!RCAssistantValidateCommand([NSString stringWithFormat:@"rc-run-sync %@ root id", ipadId], NULL, NULL, &reject2), @"remote_validate_blocks_root", @"Should block rc-run root");
        check(!RCAssistantValidateCommand([NSString stringWithFormat:@"rc-run-sync %@ rc-run %@ lock", ipadId, deskId], NULL, NULL, &reject2), @"remote_validate_blocks_nested", @"Should block nested rc-run");
        BOOL remoteUnlockOptIn = NO, remoteUnlockToken = NO;
        check(RCAssistantValidateCommand([NSString stringWithFormat:@"rc-run-sync %@ unlock saved", ipadId], &remoteUnlockOptIn, &remoteUnlockToken, NULL) && remoteUnlockOptIn && remoteUnlockToken, @"remote_validate_allows_unlock_saved_flags", @"Should allow rc-run-sync unlock saved keeping unlock/token flags");
        check(!RCAssistantValidateCommand([NSString stringWithFormat:@"rc-run-sync %@", ipadId], NULL, NULL, &reject2), @"remote_validate_blocks_missing_inner", @"Should block rc-run without a command");

        // No client set up: a clear error naming the missing setup, not "Could not understand"
        RCAssistantContext *noClientsCtx = makeTestContext(NULL, NULL, NULL, NULL, NULL, NULL);
        noClientsCtx.remoteClientsProvider = ^NSArray<NSDictionary<NSString *, id> *> * { return @[]; };
        assertCode(@"lower the volume of ipad", noClientsCtx, pol, @"no_remote_client", @"remote_no_client_setup");

        // A device that is set up, asked for something the parser does not know, says
        // which device and which part, instead of blaming the device's setup.
        RCAssistantPlan *unknownOnIpad = RCAssistantParse(@"set playback to ipad", ctx, pol);
        check(!unknownOnIpad.ok && [unknownOnIpad.code isEqualToString:@"no_remote_match"] &&
              [unknownOnIpad.spokenReply containsString:@"iPad"],
              @"remote_unparsed_command_names_device",
              [NSString stringWithFormat:@"ok=%d code=%@ spoken=%@", unknownOnIpad.ok, unknownOnIpad.code, unknownOnIpad.spokenReply]);

        // Sole client with a non-device name: the plain word for the other kind maps to it
        RCAssistantContext *bedroomCtx = makeTestContext(NULL, NULL, NULL, NULL, NULL, NULL);
        bedroomCtx.remoteClientsProvider = ^NSArray<NSDictionary<NSString *, id> *> * {
            return @[@{@"id": @"33333333-3333-3333-3333-333333333333", @"name": @"Bedroom"}];
        };
        assertStepCmd(@"lower the volume of ipad", bedroomCtx, pol, @"rc-run-sync 33333333-3333-3333-3333-333333333333 vol down", @"remote_sole_client_generic_ipad");

        // Two clients with the same name: ambiguous, lists both
        RCAssistantContext *ambClientsCtx = makeTestContext(NULL, NULL, NULL, NULL, NULL, NULL);
        ambClientsCtx.remoteClientsProvider = ^NSArray<NSDictionary<NSString *, id> *> * {
            return @[
                @{@"id": @"11111111-1111-1111-1111-111111111111", @"name": @"iPad"},
                @{@"id": @"44444444-4444-4444-4444-444444444444", @"name": @"iPad"},
            ];
        };
        assertCode(@"lower the volume of ipad", ambClientsCtx, pol, @"ambiguous", @"remote_ambiguous_two_ipads");

        // Underscores and quoted text survive normalization for raw commands.
        assertStepCmd(@"ha turn off light.desk_led", ctx, pol, @"ha turn_off light.desk_led", @"ha_turn_off_keeps_entity_underscore");
        assertStepCmd(@"ha turn on light.desk_led", ctx, pol, @"ha turn_on light.desk_led", @"ha_turn_on_keeps_entity_underscore");
        assertStepCmd(@"ha toggle light.desk_led", ctx, pol, @"ha toggle light.desk_led", @"ha_toggle_keeps_entity_underscore");
        assertStepCmd(@"toast \"Hi\"", ctx, pol, @"toast \"Hi\"", @"toast_keeps_quoted_text_case");
        assertStepCmd(@"toast \"hi\"", ctx, pol, @"toast \"hi\"", @"toast_runs_directly");
        check(RCAssistantValidateCommand(@"toast \"Hi\"", NULL, NULL, NULL), @"allow_toast", @"Should allow toast");
        check(RCAssistantValidateCommand(@"ha turn_off light.desk_led", NULL, NULL, NULL), @"allow_ha", @"Should allow ha");

        // Pair device list queries, like the CLI airplay/bluetooth lists.
        assertStepCmd(@"bluetooth list", ctx, pol, @"bluetooth list", @"bluetooth_list");
        assertStepCmd(@"list paired bluetooth devices", ctx, pol, @"bluetooth list", @"bluetooth_list_synonym");
        assertStepCmd(@"airplay list", ctx, pol, @"airplay list", @"airplay_list");
        assertStepCmd(@"list airplay speakers", ctx, pol, @"airplay list", @"airplay_list_synonym");
        RCAssistantPlan *btList = RCAssistantParse(@"bluetooth list", ctx, pol);
        check(btList.ok && btList.steps.count == 1 && btList.steps[0].isQuery &&
              [btList.steps[0].summary isEqualToString:@"List paired Bluetooth devices"],
              @"bluetooth_list_is_query",
              [NSString stringWithFormat:@"ok=%d steps=%lu isQuery=%d", btList.ok, (unsigned long)btList.steps.count,
               btList.steps.count ? btList.steps[0].isQuery : -1]);
        RCAssistantPlan *airList = RCAssistantParse(@"airplay list", ctx, pol);
        check(airList.ok && airList.steps.count == 1 && airList.steps[0].isQuery &&
              [airList.steps[0].summary isEqualToString:@"List AirPlay devices"],
              @"airplay_list_is_query",
              [NSString stringWithFormat:@"ok=%d steps=%lu isQuery=%d", airList.ok, (unsigned long)airList.steps.count,
               airList.steps.count ? airList.steps[0].isQuery : -1]);

        printf("RCAssistant tests: %d/%d passed (%d failed)\n", g_total - g_failed, g_total, g_failed);
        return g_failed > 0 ? 1 : 0;
    }
}
