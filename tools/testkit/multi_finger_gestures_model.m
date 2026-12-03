// macOS: clang -fobjc-arc -framework Foundation tools/testkit/multi_finger_gestures_model.m -o /tmp/rc-mf && /tmp/rc-mf
// The gesture engine itself is pure C (Tweak/RCMultiFingerGestures.h): this drives it with
// synthetic digitizer frames, for 2 through 5 fingers and for the count rules between them.
#include "../../Tweak/RCMultiFingerGestures.h"
#include <stdio.h>
#include <stdlib.h>

static const double kTestS = 390.0;
static const double kTestL = 844.0;

static void expect(bool cond, const char *msg) {
    if (!cond) {
        fprintf(stderr, "FAIL: %s\n", msg);
        exit(1);
    }
}

// Every gesture bound, for 2 through 5 fingers, and this engine firing all of them
static RCMFConfig allConfig(void) {
    RCMFConfig cfg;
    memset(&cfg, 0, sizeof(cfg));
    for (int n = 2; n <= RCMF_MAX_FINGERS; n++) {
        cfg.kinds[n] = RCMFMaskAnyTrigger;
        cfg.fire[n] = RCMFMaskAnyTrigger;
    }
    cfg.swipeDistance = 32.0;
    cfg.topSlideDistance = 28.0;
    cfg.bottomSlideDistance = 28.0;
    return cfg;
}

static RCMFFrame step(RCMFState *s, uint32_t mask, const double *xs, const double *ys, double now,
                      RCMFOrientation orient, const RCMFConfig *cfg,
                      uint32_t topStrict, uint32_t topLoose, uint32_t bottomStrict, uint32_t bottomLoose) {
    return RCMFProcessFrame(s, mask, xs, ys, now, kTestS, kTestL, orient, cfg,
                            topStrict, topLoose, bottomStrict, bottomLoose);
}

static RCMFFrame stepPlain(RCMFState *s, uint32_t mask, const double *xs, const double *ys, double now,
                           RCMFOrientation orient, const RCMFConfig *cfg) {
    return step(s, mask, xs, ys, now, orient, cfg, 0, 0, 0, 0);
}

static void feedLiftAll(RCMFState *s, double now, const RCMFConfig *cfg) {
    double xs[32] = {0}, ys[32] = {0};
    stepPlain(s, 0, xs, ys, now, RCMFOrientPortrait, cfg);
}

static void setPoint(double *xs, double *ys, int slot, double x, double y) {
    xs[slot] = x / kTestS;
    ys[slot] = y / kTestL;
}

// A chord of `n` fingers in a row, `gap` points apart, centred on (cx, cy)
static void placeRow(double *xs, double *ys, int n, double cx, double cy, double gap) {
    for (int i = 0; i < n; i++) {
        setPoint(xs, ys, i, cx + (i - (n - 1) / 2.0) * gap, cy);
    }
}

int main(void) {
    double xs[32] = {0}, ys[32] = {0};
    RCMFState s;
    RCMFReset(&s);
    RCMFConfig allCfg = allConfig();

    // 1. A clean 2-finger tap (simultaneous down, a slight lift stagger)
    setPoint(xs, ys, 0, 140, 400);
    setPoint(xs, ys, 1, 240, 400);
    expect(stepPlain(&s, 0x3, xs, ys, 1.000, RCMFOrientPortrait, &allCfg).trigger == RCMFTriggerNone, "tap down");
    expect(stepPlain(&s, 0x3, xs, ys, 1.040, RCMFOrientPortrait, &allCfg).trigger == RCMFTriggerNone, "tap hold");
    expect(stepPlain(&s, 0x2, xs, ys, 1.070, RCMFOrientPortrait, &allCfg).trigger == RCMFTriggerNone, "tap lift 0");
    RCMFFrame tap = stepPlain(&s, 0x0, xs, ys, 1.095, RCMFOrientPortrait, &allCfg);
    expect(tap.trigger == RCMFTriggerTap && tap.fingers == 2, "tap fires on lift 1");

    // 2. A resting thumb (>140ms) followed by a second finger tap must NOT fire
    RCMFReset(&s);
    setPoint(xs, ys, 0, 30, 500);
    expect(stepPlain(&s, 0x1, xs, ys, 2.000, RCMFOrientPortrait, &allCfg).trigger == RCMFTriggerNone, "thumb down");
    setPoint(xs, ys, 1, 200, 400);
    expect(stepPlain(&s, 0x3, xs, ys, 2.200, RCMFOrientPortrait, &allCfg).trigger == RCMFTriggerNone, "late finger 2");
    expect(stepPlain(&s, 0x1, xs, ys, 2.260, RCMFOrientPortrait, &allCfg).trigger == RCMFTriggerNone, "late finger 2 lift");
    expect(stepPlain(&s, 0x0, xs, ys, 2.290, RCMFOrientPortrait, &allCfg).trigger == RCMFTriggerNone, "resting thumb never fires tap");

    // 3. Staggered two-thumb typing (lift gap 120ms > 95ms) must NOT fire tap
    RCMFReset(&s);
    setPoint(xs, ys, 0, 100, 700);
    setPoint(xs, ys, 1, 280, 700);
    stepPlain(&s, 0x1, xs, ys, 3.000, RCMFOrientPortrait, &allCfg);
    stepPlain(&s, 0x3, xs, ys, 3.040, RCMFOrientPortrait, &allCfg);
    stepPlain(&s, 0x2, xs, ys, 3.060, RCMFOrientPortrait, &allCfg);
    expect(stepPlain(&s, 0x0, xs, ys, 3.180, RCMFOrientPortrait, &allCfg).trigger == RCMFTriggerNone, "typing lift stagger rejected");

    // 4. A slot bounce / double tap before full release must NOT fire tap
    RCMFReset(&s);
    stepPlain(&s, 0x3, xs, ys, 4.000, RCMFOrientPortrait, &allCfg);
    stepPlain(&s, 0x2, xs, ys, 4.040, RCMFOrientPortrait, &allCfg);
    stepPlain(&s, 0x3, xs, ys, 4.070, RCMFOrientPortrait, &allCfg);
    expect(stepPlain(&s, 0x0, xs, ys, 4.100, RCMFOrientPortrait, &allCfg).trigger == RCMFTriggerNone, "bounce slot reuse rejected");

    // 5. Three fingers never fire a two-finger trigger, and the other way round
    RCMFConfig twoOnly = allConfig();
    twoOnly.kinds[3] = twoOnly.fire[3] = 0;
    RCMFReset(&s);
    placeRow(xs, ys, 2, 160, 400, 100);
    stepPlain(&s, 0x3, xs, ys, 5.000, RCMFOrientPortrait, &twoOnly);
    placeRow(xs, ys, 3, 160, 400, 90);
    stepPlain(&s, 0x7, xs, ys, 5.020, RCMFOrientPortrait, &twoOnly);
    stepPlain(&s, 0x0, xs, ys, 5.060, RCMFOrientPortrait, &twoOnly);
    expect(stepPlain(&s, 0x0, xs, ys, 5.100, RCMFOrientPortrait, &twoOnly).trigger == RCMFTriggerNone, "3 fingers never fire a 2-finger trigger");

    RCMFConfig threeOnly = allConfig();
    threeOnly.kinds[2] = threeOnly.fire[2] = 0;
    RCMFReset(&s);
    placeRow(xs, ys, 2, 160, 400, 90);
    expect(stepPlain(&s, 0x3, xs, ys, 6.000, RCMFOrientPortrait, &threeOnly).trigger == RCMFTriggerNone, "2-finger down with three-finger gestures bound");
    expect(stepPlain(&s, 0x0, xs, ys, 6.060, RCMFOrientPortrait, &threeOnly).trigger == RCMFTriggerNone, "2 fingers never fire a 3-finger trigger");
    RCMFReset(&s);
    placeRow(xs, ys, 3, 160, 400, 90);
    expect(stepPlain(&s, 0x7, xs, ys, 6.200, RCMFOrientPortrait, &threeOnly).trigger == RCMFTriggerNone, "3-finger down");
    expect(stepPlain(&s, 0x0, xs, ys, 6.260, RCMFOrientPortrait, &threeOnly).trigger == RCMFTriggerTap, "3 fingers fire the 3-finger tap");

    // 6. Portrait 2-finger swipes (L/R/U/D) and the other orientations
    struct { double dx; double dy; RCMFOrientation orient; RCMFTrigger expected; const char *name; } swipes[] = {
        { -45,   0, RCMFOrientPortrait,           RCMFTriggerSwipeLeft,  "portrait swipe left" },
        {  45,   0, RCMFOrientPortrait,           RCMFTriggerSwipeRight, "portrait swipe right" },
        {   0, -45, RCMFOrientPortrait,           RCMFTriggerSwipeUp,    "portrait swipe up" },
        {   0,  45, RCMFOrientPortrait,           RCMFTriggerSwipeDown,  "portrait swipe down" },
        {  45,   0, RCMFOrientPortraitUpsideDown, RCMFTriggerSwipeLeft,  "upsidedown swipe left" },
        {   0, -45, RCMFOrientLandscapeLeft,      RCMFTriggerSwipeRight, "landscapeLeft swipe right" },
        {  45,   0, RCMFOrientLandscapeLeft,      RCMFTriggerSwipeDown,  "landscapeLeft swipe down" },
        {   0, -45, RCMFOrientLandscapeRight,     RCMFTriggerSwipeLeft,  "landscapeRight swipe left" },
        {  45,   0, RCMFOrientLandscapeRight,     RCMFTriggerSwipeUp,    "landscapeRight swipe up" },
    };
    for (size_t i = 0; i < sizeof(swipes) / sizeof(swipes[0]); i++) {
        RCMFReset(&s);
        setPoint(xs, ys, 0, 150, 400);
        setPoint(xs, ys, 1, 230, 400);
        double t = 10.0 + (double)i;
        stepPlain(&s, 0x3, xs, ys, t, swipes[i].orient, &allCfg);
        setPoint(xs, ys, 0, 150 + swipes[i].dx, 400 + swipes[i].dy);
        setPoint(xs, ys, 1, 230 + swipes[i].dx, 400 + swipes[i].dy);
        RCMFFrame got = stepPlain(&s, 0x3, xs, ys, t + 0.08, swipes[i].orient, &allCfg);
        expect(got.trigger == swipes[i].expected && got.fingers == 2, swipes[i].name);
        // Must not fire again before lifting
        setPoint(xs, ys, 0, 150 + swipes[i].dx * 2, 400 + swipes[i].dy * 2);
        setPoint(xs, ys, 1, 230 + swipes[i].dx * 2, 400 + swipes[i].dy * 2);
        expect(stepPlain(&s, 0x3, xs, ys, t + 0.14, swipes[i].orient, &allCfg).trigger == RCMFTriggerNone, "no repeat before lift");
        feedLiftAll(&s, t + 0.18, &allCfg);
    }

    // 7. A resting thumb + one-finger swipe must NOT fire
    RCMFReset(&s);
    setPoint(xs, ys, 0, 100, 400);
    setPoint(xs, ys, 1, 220, 400);
    stepPlain(&s, 0x3, xs, ys, 20.0, RCMFOrientPortrait, &allCfg);
    setPoint(xs, ys, 1, 280, 400);
    expect(stepPlain(&s, 0x3, xs, ys, 20.08, RCMFOrientPortrait, &allCfg).trigger == RCMFTriggerNone, "one stationary + one swipe rejected");

    // 8. A bar owns its direction: a downward slide there fires the bar trigger, and never the
    //    general swipe down, while a sideways swipe still fires.
    RCMFConfig barFires = allConfig();
    RCMFReset(&s);
    setPoint(xs, ys, 0, 150, 40);
    setPoint(xs, ys, 1, 230, 40);
    uint32_t both = 0x3;
    step(&s, both, xs, ys, 21.0, RCMFOrientPortrait, &barFires, both, both, 0, 0);
    setPoint(xs, ys, 0, 150, 90);
    setPoint(xs, ys, 1, 230, 90);
    RCMFFrame bar = step(&s, both, xs, ys, 21.08, RCMFOrientPortrait, &barFires, both, both, 0, 0);
    expect(bar.trigger == RCMFTriggerTopSlideDown && bar.fingers == 2, "top bar slide down fires");

    // The same chord with the bar trigger not bound: the general swipe down never fires either
    RCMFConfig barWanted = allConfig();
    barWanted.kinds[2] = RCMFMaskAnyTrigger | RCMFMaskTopSlideDown;
    barWanted.fire[2] = RCMFMaskAnyTrigger & ~(RCMFMaskTopSlideDown | RCMFMaskBottomSlideUp); // as the two-finger bar slide still is: fired by UIKit
    RCMFReset(&s);
    setPoint(xs, ys, 0, 150, 40);
    setPoint(xs, ys, 1, 230, 40);
    step(&s, both, xs, ys, 21.5, RCMFOrientPortrait, &barWanted, both, both, 0, 0);
    setPoint(xs, ys, 0, 150, 90);
    setPoint(xs, ys, 1, 230, 90);
    expect(step(&s, both, xs, ys, 21.58, RCMFOrientPortrait, &barWanted, both, both, 0, 0).trigger == RCMFTriggerNone, "top bar suppresses the general swipe down");

    // ... and a sideways swipe from the top still fires
    RCMFReset(&s);
    setPoint(xs, ys, 0, 150, 40);
    setPoint(xs, ys, 1, 230, 40);
    step(&s, both, xs, ys, 21.7, RCMFOrientPortrait, &barFires, both, both, 0, 0);
    setPoint(xs, ys, 0, 195, 40);
    setPoint(xs, ys, 1, 275, 40);
    expect(step(&s, both, xs, ys, 21.78, RCMFOrientPortrait, &barFires, both, both, 0, 0).trigger == RCMFTriggerSwipeRight, "sideways swipe from the top still fires");

    // 9. Pinch-to-zoom (even with 35 deg drift) must NOT fire swipe or rotate
    RCMFReset(&s);
    setPoint(xs, ys, 0, 160, 400);
    setPoint(xs, ys, 1, 230, 400); // sep = 70
    stepPlain(&s, 0x3, xs, ys, 22.0, RCMFOrientPortrait, &allCfg);
    double cx = 195.0, cy = 400.0, r2 = 105.0, ang = 40.0 * M_PI / 180.0;
    setPoint(xs, ys, 0, cx - r2 * cos(ang), cy - r2 * sin(ang));
    setPoint(xs, ys, 1, cx + r2 * cos(ang), cy + r2 * sin(ang));
    expect(stepPlain(&s, 0x3, xs, ys, 22.10, RCMFOrientPortrait, &allCfg).trigger == RCMFTriggerNone, "sloppy pinch rejected");

    // 10. Clean 2-finger CW rotation across multiple steps (and across the +/- pi boundary)
    RCMFReset(&s);
    double r = 70.0;
    double a0 = 165.0 * M_PI / 180.0;
    setPoint(xs, ys, 0, cx - r * cos(a0), cy - r * sin(a0));
    setPoint(xs, ys, 1, cx + r * cos(a0), cy + r * sin(a0));
    stepPlain(&s, 0x3, xs, ys, 23.00, RCMFOrientPortrait, &allCfg);
    RCMFTrigger rotCW = RCMFTriggerNone;
    for (int k = 1; k <= 5; k++) {
        double a = a0 + k * (10.0 * M_PI / 180.0);
        setPoint(xs, ys, 0, cx - r * cos(a), cy - r * sin(a));
        setPoint(xs, ys, 1, cx + r * cos(a), cy + r * sin(a));
        rotCW = stepPlain(&s, 0x3, xs, ys, 23.00 + k * 0.02, RCMFOrientPortrait, &allCfg).trigger;
        if (rotCW != RCMFTriggerNone) break;
    }
    expect(rotCW == RCMFTriggerRotateCW, "CW rotation across pi boundary");

    // 11. Clean 2-finger CCW rotation (one finger anchored)
    RCMFReset(&s);
    setPoint(xs, ys, 0, 150, 400);
    setPoint(xs, ys, 1, 270, 400);
    stepPlain(&s, 0x3, xs, ys, 24.00, RCMFOrientPortrait, &allCfg);
    RCMFTrigger rotCCW = RCMFTriggerNone;
    for (int k = 1; k <= 5; k++) {
        double a = -k * (10.0 * M_PI / 180.0);
        setPoint(xs, ys, 1, 150 + 120 * cos(a), 400 + 120 * sin(a));
        rotCCW = stepPlain(&s, 0x3, xs, ys, 24.00 + k * 0.02, RCMFOrientPortrait, &allCfg).trigger;
        if (rotCCW != RCMFTriggerNone) break;
    }
    expect(rotCCW == RCMFTriggerRotateCCW, "CCW anchored rotation");

    // 12. A trigger that isn't bound is ignored
    RCMFConfig rightOnly = allConfig();
    rightOnly.kinds[2] = rightOnly.fire[2] = RCMFMaskSwipeRight;
    RCMFReset(&s);
    setPoint(xs, ys, 0, 150, 400);
    setPoint(xs, ys, 1, 230, 400);
    stepPlain(&s, 0x3, xs, ys, 25.00, RCMFOrientPortrait, &rightOnly);
    setPoint(xs, ys, 0, 100, 400);
    setPoint(xs, ys, 1, 180, 400);
    expect(stepPlain(&s, 0x3, xs, ys, 25.08, RCMFOrientPortrait, &rightOnly).trigger == RCMFTriggerNone, "unbound swipe ignored");

    // 13. A 3-finger tap
    RCMFReset(&s);
    placeRow(xs, ys, 3, 195, 420, 90);
    expect(stepPlain(&s, 0x7, xs, ys, 30.00, RCMFOrientPortrait, &allCfg).trigger == RCMFTriggerNone, "3-finger tap down");
    stepPlain(&s, 0x3, xs, ys, 30.05, RCMFOrientPortrait, &allCfg);
    stepPlain(&s, 0x1, xs, ys, 30.08, RCMFOrientPortrait, &allCfg);
    RCMFFrame threeTap = stepPlain(&s, 0x0, xs, ys, 30.10, RCMFOrientPortrait, &allCfg);
    expect(threeTap.trigger == RCMFTriggerTap && threeTap.fingers == 3, "3-finger tap fires with three fingers");

    // 14. A 3-finger swipe
    RCMFReset(&s);
    placeRow(xs, ys, 3, 195, 400, 90);
    stepPlain(&s, 0x7, xs, ys, 31.00, RCMFOrientPortrait, &allCfg);
    for (int i = 0; i < 3; i++) setPoint(xs, ys, i, 195 + (i - 1) * 90.0, 400 - 50);
    RCMFFrame threeSwipe = stepPlain(&s, 0x7, xs, ys, 31.08, RCMFOrientPortrait, &allCfg);
    expect(threeSwipe.trigger == RCMFTriggerSwipeUp && threeSwipe.fingers == 3, "3-finger swipe up fires");

    // 15. A 3-finger rotation
    RCMFReset(&s);
    double rc3 = 80.0;
    for (int i = 0; i < 3; i++) {
        double a = i * 2.0 * M_PI / 3.0;
        setPoint(xs, ys, i, cx + rc3 * cos(a), cy + rc3 * sin(a));
    }
    stepPlain(&s, 0x7, xs, ys, 32.00, RCMFOrientPortrait, &allCfg);
    RCMFTrigger rot3 = RCMFTriggerNone;
    for (int k = 1; k <= 6; k++) {
        for (int i = 0; i < 3; i++) {
            double a = i * 2.0 * M_PI / 3.0 + k * (10.0 * M_PI / 180.0);
            setPoint(xs, ys, i, cx + rc3 * cos(a), cy + rc3 * sin(a));
        }
        rot3 = stepPlain(&s, 0x7, xs, ys, 32.00 + k * 0.02, RCMFOrientPortrait, &allCfg).trigger;
        if (rot3 != RCMFTriggerNone) break;
    }
    expect(rot3 == RCMFTriggerRotateCW, "3-finger rotation fires");

    // 16. A 3-finger bar slide, which only the engine can do
    RCMFReset(&s);
    placeRow(xs, ys, 3, 195, 40, 60);
    step(&s, 0x7, xs, ys, 33.00, RCMFOrientPortrait, &allCfg, 0x7, 0x7, 0, 0);
    for (int i = 0; i < 3; i++) setPoint(xs, ys, i, 195 + (i - 1) * 60.0, 100);
    RCMFFrame bar3 = step(&s, 0x7, xs, ys, 33.08, RCMFOrientPortrait, &allCfg, 0x7, 0x7, 0, 0);
    expect(bar3.trigger == RCMFTriggerTopSlideDown && bar3.fingers == 3, "3-finger top slide down fires");

    // 17. Four fingers have to all be there: a fourth landing inside the window re-locks, outside
    //     it disqualifies, and a fourth with nothing bound disqualifies.
    RCMFReset(&s);
    placeRow(xs, ys, 3, 195, 420, 80);
    stepPlain(&s, 0x7, xs, ys, 34.00, RCMFOrientPortrait, &allCfg);
    setPoint(xs, ys, 3, 195, 500);
    expect(stepPlain(&s, 0xF, xs, ys, 34.05, RCMFOrientPortrait, &allCfg).trigger == RCMFTriggerNone, "4th finger re-locks inside the window");
    expect(stepPlain(&s, 0x0, xs, ys, 34.09, RCMFOrientPortrait, &allCfg).trigger == RCMFTriggerTap, "a re-locked chord of four is a 4-finger tap");
    (void)0;

    RCMFConfig threeOnlyAgain = allConfig();
    threeOnlyAgain.kinds[4] = threeOnlyAgain.fire[4] = 0;
    RCMFReset(&s);
    placeRow(xs, ys, 3, 195, 420, 80);
    stepPlain(&s, 0x7, xs, ys, 35.00, RCMFOrientPortrait, &threeOnlyAgain);
    setPoint(xs, ys, 3, 195, 500);
    stepPlain(&s, 0xF, xs, ys, 35.05, RCMFOrientPortrait, &threeOnlyAgain);
    stepPlain(&s, 0x7, xs, ys, 35.08, RCMFOrientPortrait, &threeOnlyAgain);
    expect(stepPlain(&s, 0x0, xs, ys, 35.12, RCMFOrientPortrait, &threeOnlyAgain).trigger == RCMFTriggerNone, "4th finger with nothing bound disqualifies");

    RCMFReset(&s);
    placeRow(xs, ys, 3, 195, 420, 80);
    stepPlain(&s, 0x7, xs, ys, 36.00, RCMFOrientPortrait, &allCfg);
    setPoint(xs, ys, 3, 195, 500);
    stepPlain(&s, 0xF, xs, ys, 36.40, RCMFOrientPortrait, &allCfg); // 400ms later
    stepPlain(&s, 0x0, xs, ys, 36.44, RCMFOrientPortrait, &allCfg);
    expect(stepPlain(&s, 0x0, xs, ys, 36.48, RCMFOrientPortrait, &allCfg).trigger == RCMFTriggerNone, "a late 4th finger disqualifies");

    // 18. A 4-finger tap
    RCMFReset(&s);
    placeRow(xs, ys, 4, 195, 420, 60);
    stepPlain(&s, 0xF, xs, ys, 37.00, RCMFOrientPortrait, &allCfg);
    stepPlain(&s, 0x7, xs, ys, 37.05, RCMFOrientPortrait, &allCfg);
    stepPlain(&s, 0x3, xs, ys, 37.07, RCMFOrientPortrait, &allCfg);
    stepPlain(&s, 0x1, xs, ys, 37.09, RCMFOrientPortrait, &allCfg);
    RCMFFrame fourTap = stepPlain(&s, 0x0, xs, ys, 37.10, RCMFOrientPortrait, &allCfg);
    expect(fourTap.trigger == RCMFTriggerTap && fourTap.fingers == 4, "4-finger tap fires with four fingers");

    // 19. More fingers than the engine handles never fire a 5-finger trigger
    RCMFReset(&s);
    placeRow(xs, ys, 5, 195, 420, 50);
    stepPlain(&s, 0x1F, xs, ys, 38.00, RCMFOrientPortrait, &allCfg);
    setPoint(xs, ys, 5, 195, 300);
    expect(stepPlain(&s, 0x3F, xs, ys, 38.05, RCMFOrientPortrait, &allCfg).trigger == RCMFTriggerNone, "six fingers are disqualified");

    puts("PASS: multi-finger gesture model");
    return 0;
}
