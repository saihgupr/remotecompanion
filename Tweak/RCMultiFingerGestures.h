#ifndef RC_MULTI_FINGER_GESTURES_H
#define RC_MULTI_FINGER_GESTURES_H

#include <float.h>
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

// Screen-wide multi-finger gesture recognizer driven by raw HID digitizer slots. Two to five
// fingers, with the count part of the gesture: a 3-finger swipe never fires a 2-finger trigger.
// Coordinates arriving here must already be scaled to upright portrait points (x * S, y * L) so
// distance and angle checks are aspect-ratio-correct.

#define RCMF_MAX_FINGERS 5

typedef enum {
    RCMFOrientPortrait = 0,
    RCMFOrientPortraitUpsideDown = 1,
    RCMFOrientLandscapeLeft = 2,
    RCMFOrientLandscapeRight = 3,
} RCMFOrientation;

enum {
    RCMFMaskTap            = 1u << 0,
    RCMFMaskSwipeLeft      = 1u << 1,
    RCMFMaskSwipeRight     = 1u << 2,
    RCMFMaskSwipeUp        = 1u << 3,
    RCMFMaskSwipeDown      = 1u << 4,
    RCMFMaskRotateCW       = 1u << 5,
    RCMFMaskRotateCCW      = 1u << 6,
    RCMFMaskTopSlideDown   = 1u << 7,
    RCMFMaskBottomSlideUp  = 1u << 8,
    RCMFMaskAnySwipe   = RCMFMaskSwipeLeft | RCMFMaskSwipeRight | RCMFMaskSwipeUp | RCMFMaskSwipeDown,
    RCMFMaskAnyRotate  = RCMFMaskRotateCW | RCMFMaskRotateCCW,
    RCMFMaskAnyTrigger = 0x1FFu,
};

typedef enum {
    RCMFTriggerNone = 0,
    RCMFTriggerTap,
    RCMFTriggerSwipeLeft,
    RCMFTriggerSwipeRight,
    RCMFTriggerSwipeUp,
    RCMFTriggerSwipeDown,
    RCMFTriggerRotateCW,
    RCMFTriggerRotateCCW,
    RCMFTriggerTopSlideDown,
    RCMFTriggerBottomSlideUp,
} RCMFTrigger;

typedef enum {
    RCMFPhaseIdle = 0,
    RCMFPhaseOneDown,
    RCMFPhaseTracking,
    RCMFPhaseTriggered,
    RCMFPhaseDisqualified,
} RCMFPhase;

typedef struct {
    double x;
    double y;
} RCMFPoint;

// kinds[n]: the gestures bound for n fingers, whether the engine fires them or not (the two-finger
// bar slides are still fired by the UIKit path, but their direction belongs to the bar either way).
// fire[n]: the ones this engine fires. swipeDistance is how far each finger moves on average before
// a swipe counts; the slide distances are how far the fingers move across their bar.
typedef struct {
    uint32_t kinds[6];
    uint32_t fire[6];
    double swipeDistance;
    double topSlideDistance;
    double bottomSlideDistance;
} RCMFConfig;

typedef struct {
    RCMFPhase phase;
    uint8_t locked;                    // the finger count in play (1 while one finger is down)
    uint8_t n;                         // slots being tracked
    uint8_t slot[RCMF_MAX_FINGERS];
    RCMFPoint start[RCMF_MAX_FINGERS];
    RCMFPoint prev[RCMF_MAX_FINGERS];
    double downTime[RCMF_MAX_FINGERS];
    double liftTime[RCMF_MAX_FINGERS];
    double maxMove[RCMF_MAX_FINGERS];
    double firstDownTime;
    double startSpread;                // 2 x the mean distance from the centroid; separation for two
    double cumAngle;
    RCMFPoint startCentroid;
    bool sawFullChord;
    bool tapEligible;
    bool barTop;                       // one finger on the bar, all of them near it
    bool barBottom;
    RCMFOrientation orientation;
} RCMFState;

typedef struct {
    RCMFTrigger trigger;
    uint8_t fingers;
} RCMFFrame;

static inline void RCMFReset(RCMFState *s) {
    memset(s, 0, sizeof(*s));
    s->phase = RCMFPhaseIdle;
}

static inline int RCMFCountBits(uint32_t mask) {
    int count = 0;
    while (mask) {
        mask &= (mask - 1u);
        count++;
    }
    return count;
}

static inline RCMFPoint RCMFSlotPoint(const double *xs, const double *ys, uint8_t slot, double S, double L) {
    RCMFPoint p = { xs[slot] * S, ys[slot] * L };
    return p;
}

static inline double RCMFDist(RCMFPoint a, RCMFPoint b) {
    return hypot(b.x - a.x, b.y - a.y);
}

static inline uint32_t RCMFMaskBitForTrigger(RCMFTrigger trigger) {
    switch (trigger) {
        case RCMFTriggerTap:           return RCMFMaskTap;
        case RCMFTriggerSwipeLeft:     return RCMFMaskSwipeLeft;
        case RCMFTriggerSwipeRight:    return RCMFMaskSwipeRight;
        case RCMFTriggerSwipeUp:       return RCMFMaskSwipeUp;
        case RCMFTriggerSwipeDown:     return RCMFMaskSwipeDown;
        case RCMFTriggerRotateCW:      return RCMFMaskRotateCW;
        case RCMFTriggerRotateCCW:     return RCMFMaskRotateCCW;
        case RCMFTriggerTopSlideDown:  return RCMFMaskTopSlideDown;
        case RCMFTriggerBottomSlideUp: return RCMFMaskBottomSlideUp;
        default:                       return 0;
    }
}

// Physical (window-space) delta -> logical delta as the user sees it
static inline void RCMFUserDelta(double dxPhys, double dyPhys, RCMFOrientation orient, double *outDX, double *outDY) {
    double ux = dxPhys, uy = dyPhys;
    if (orient == RCMFOrientPortraitUpsideDown) {
        ux = -dxPhys; uy = -dyPhys;
    } else if (orient == RCMFOrientLandscapeLeft) {
        ux = -dyPhys; uy = dxPhys;
    } else if (orient == RCMFOrientLandscapeRight) {
        ux = dyPhys; uy = -dxPhys;
    }
    if (outDX) *outDX = ux;
    if (outDY) *outDY = uy;
}

// A bar owns a chord when at least one finger is on the bar itself and every finger is near it
static inline bool RCMFBarPriority(uint32_t tracked, uint32_t strict, uint32_t loose) {
    return (tracked & strict) != 0 && (tracked & ~loose) == 0;
}

static inline bool RCMFConfigHasAny(const RCMFConfig *cfg) {
    if (!cfg) return false;
    for (int n = 2; n <= RCMF_MAX_FINGERS; n++) {
        if (cfg->kinds[n] & RCMFMaskAnyTrigger) return true;
    }
    return false;
}

// Starts a chord with the fingers currently down. `tapEligible` says whether the fingers landed
// quickly and still enough to be a tap; firstDownTime is the caller's to keep.
static inline void RCMFBeginTracking(RCMFState *s, uint32_t mask, const double *xs, const double *ys,
                                     double now, double S, double L, bool tapEligible,
                                     uint32_t topStrict, uint32_t topLoose,
                                     uint32_t bottomStrict, uint32_t bottomLoose,
                                     RCMFOrientation orientation) {
    s->phase = RCMFPhaseTracking;
    s->locked = (uint8_t)RCMFCountBits(mask);
    s->n = 0;
    uint32_t rest = mask;
    while (rest && s->n < RCMF_MAX_FINGERS) {
        uint8_t slot = (uint8_t)__builtin_ctz(rest);
        rest &= rest - 1u;
        RCMFPoint p = RCMFSlotPoint(xs, ys, slot, S, L);
        s->slot[s->n] = slot;
        s->start[s->n] = p;
        s->prev[s->n] = p;
        s->downTime[s->n] = now;
        s->liftTime[s->n] = 0;
        s->maxMove[s->n] = 0;
        s->n++;
    }
    if (s->n == 0) {
        s->phase = RCMFPhaseIdle;
        return;
    }
    uint32_t tracked = 0;
    double cx = 0, cy = 0;
    for (int i = 0; i < s->n; i++) {
        tracked |= 1u << s->slot[i];
        cx += s->start[i].x;
        cy += s->start[i].y;
    }
    cx /= s->n;
    cy /= s->n;
    double spread = 0;
    for (int i = 0; i < s->n; i++) {
        spread += hypot(s->start[i].x - cx, s->start[i].y - cy);
    }
    s->startCentroid.x = cx;
    s->startCentroid.y = cy;
    s->startSpread = 2.0 * spread / s->n;
    s->barTop = RCMFBarPriority(tracked, topStrict, topLoose);
    s->barBottom = RCMFBarPriority(tracked, bottomStrict, bottomLoose);
    s->orientation = orientation;
    s->cumAngle = 0;
    s->tapEligible = tapEligible;
    s->sawFullChord = (s->n == s->locked);
}

// Evaluates one HID digitizer snapshot and returns a trigger once recognized. topStrict/topLoose
// and bottomStrict/bottomLoose are the slots in each bar's region this frame (the strict region is
// the bar itself, the loose one the widened landing area).
static inline RCMFFrame RCMFProcessFrame(
    RCMFState *s,
    uint32_t mask,
    const double *xs,
    const double *ys,
    double now,
    double S,
    double L,
    RCMFOrientation orientation,
    const RCMFConfig *cfg,
    uint32_t topStrict,
    uint32_t topLoose,
    uint32_t bottomStrict,
    uint32_t bottomLoose
) {
    RCMFFrame out = { RCMFTriggerNone, 0 };
    if (!RCMFConfigHasAny(cfg) || S <= 0 || L <= 0) {
        RCMFReset(s);
        return out;
    }

    // Timing and geometry thresholds tuned against real multi-touch jitter, fast two-thumb typing,
    // resting-thumb scrolling and pinch-to-zoom.
    const double kChordTapDownMax   = 0.095;
    const double kChordJoinMax      = 0.140;
    const double kChordTapLiftMax   = 0.095;
    const double kTapMaxDuration    = 0.280;
    const double kTapMaxMove        = 15.0;
    const double kOneDownMaxMove    = 20.0;
    const double kSwipeMinAvgMove   = cfg->swipeDistance > 0 ? cfg->swipeDistance : 32.0;
    const double kSwipeMinFingerMove = kSwipeMinAvgMove * 0.875; // 28 of 32
    const double kSwipeAxisRatio    = 1.50;
    const double kSwipeMinCos       = 0.50;
    const double kSwipeMaxSepRatio  = 0.65;
    const double kSwipeMaxAngleRad  = 25.0 * M_PI / 180.0;
    const double kRotateMinSpread   = 40.0;
    const double kRotateMinRadius   = 15.0;
    const double kRotateMinAngleRad = 38.0 * M_PI / 180.0;
    const double kRotatePinchRatio  = 1.40;
    const double kRotateDriftRatio  = 0.65;

    int count = RCMFCountBits(mask);

    if (s->phase == RCMFPhaseTriggered || s->phase == RCMFPhaseDisqualified) {
        if (count == 0) RCMFReset(s);
        return out;
    }

    if (count > RCMF_MAX_FINGERS) {
        s->phase = RCMFPhaseDisqualified;
        return out;
    }

    if (s->phase == RCMFPhaseIdle) {
        if (count == 0) return out;
        if (count == 1) {
            uint8_t slot = (uint8_t)__builtin_ctz(mask);
            RCMFPoint p = RCMFSlotPoint(xs, ys, slot, S, L);
            s->phase = RCMFPhaseOneDown;
            s->n = 1;
            s->locked = 1;
            s->slot[0] = slot;
            s->start[0] = p;
            s->prev[0] = p;
            s->downTime[0] = now;
            s->liftTime[0] = 0;
            s->maxMove[0] = 0;
            s->firstDownTime = now;
            s->tapEligible = true;
            s->sawFullChord = false;
            return out;
        }
        s->firstDownTime = now;
        RCMFBeginTracking(s, mask, xs, ys, now, S, L, true,
                          topStrict, topLoose, bottomStrict, bottomLoose, orientation);
        return out;
    }

    if (s->phase == RCMFPhaseOneDown) {
        if (count == 0) {
            RCMFReset(s);
            return out;
        }
        if (count == 1) {
            uint8_t slot = (uint8_t)__builtin_ctz(mask);
            if (slot != s->slot[0]) {
                s->phase = RCMFPhaseDisqualified;
                return out;
            }
            RCMFPoint p = RCMFSlotPoint(xs, ys, slot, S, L);
            double mv = RCMFDist(s->start[0], p);
            if (mv > s->maxMove[0]) s->maxMove[0] = mv;
            s->prev[0] = p;
            // Once the first finger rests or drags beyond the chord window, don't let a later
            // second finger (a resting thumb, a scroll) start a gesture.
            if ((now - s->firstDownTime) > kChordJoinMax || s->maxMove[0] > kOneDownMaxMove) {
                s->phase = RCMFPhaseDisqualified;
            }
            return out;
        }
        // The second (or later) finger landed. The first one has to still be quick enough.
        uint8_t firstSlot = s->slot[0];
        double firstDown = s->downTime[0];
        double firstMove = s->maxMove[0];
        bool quick = (now - s->firstDownTime) <= kChordTapDownMax && firstMove <= kTapMaxMove;
        RCMFBeginTracking(s, mask, xs, ys, now, S, L, quick,
                          topStrict, topLoose, bottomStrict, bottomLoose, orientation);
        for (int i = 0; i < s->n; i++) {
            if (s->slot[i] == firstSlot) {
                s->downTime[i] = firstDown;
                s->maxMove[i] = firstMove;
                break;
            }
        }
        return out;
    }

    // Tracking: any finger that arrives now has to be part of the chord from the start, and the
    // chord has to be one that is bound.
    uint32_t tracked = 0;
    for (int i = 0; i < s->n; i++) tracked |= 1u << s->slot[i];
    uint32_t fresh = mask & ~tracked;
    uint32_t gone = tracked & ~mask;
    if (fresh) {
        bool withinJoin = (now - s->firstDownTime) <= kChordJoinMax;
        bool anyLifted = false;
        for (int i = 0; i < s->n; i++) {
            if (s->liftTime[i] != 0) anyLifted = true;
        }
        bool configured = count >= 2 && count <= RCMF_MAX_FINGERS && (cfg->kinds[count] & RCMFMaskAnyTrigger);
        if (!withinJoin || anyLifted || gone || !configured) {
            s->phase = RCMFPhaseDisqualified;
            return out;
        }
        // A finger added inside the join window re-locks the chord to the bigger count: the
        // gesture starts from here, keeping the tap deadline of the fingers that started it.
        double first = s->firstDownTime;
        bool quick = (now - first) <= kChordTapDownMax;
        RCMFBeginTracking(s, mask, xs, ys, now, S, L, quick,
                          topStrict, topLoose, bottomStrict, bottomLoose, orientation);
        s->firstDownTime = first;
        return out;
    }

    for (int i = 0; i < s->n; i++) {
        bool down = (mask & (1u << s->slot[i])) != 0;
        // A lifted slot that returns before the rest released is a bounce, not a new gesture
        if (down && s->liftTime[i] != 0) {
            s->phase = RCMFPhaseDisqualified;
            return out;
        }
        if (!down && s->liftTime[i] == 0) s->liftTime[i] = now;
    }

    int downCount = 0;
    for (int i = 0; i < s->n; i++) {
        if (mask & (1u << s->slot[i])) downCount++;
    }
    if (downCount == s->locked) s->sawFullChord = true;

    for (int i = 0; i < s->n; i++) {
        if (!(mask & (1u << s->slot[i]))) continue;
        RCMFPoint p = RCMFSlotPoint(xs, ys, s->slot[i], S, L);
        double mv = RCMFDist(s->start[i], p);
        if (mv > s->maxMove[i]) s->maxMove[i] = mv;
        if (s->maxMove[i] > kTapMaxMove || (now - s->firstDownTime) > kTapMaxDuration) {
            s->tapEligible = false;
        }
    }

    if (downCount == s->locked && s->locked >= 2) {
        uint32_t kinds = cfg->kinds[s->locked];
        uint32_t fire = cfg->fire[s->locked];
        if (!(kinds & RCMFMaskAnyTrigger)) return out;

        double cx = 0, cy = 0, pcx = 0, pcy = 0;
        for (int i = 0; i < s->n; i++) {
            if (!(mask & (1u << s->slot[i]))) continue;
            RCMFPoint p = RCMFSlotPoint(xs, ys, s->slot[i], S, L);
            cx += p.x; cy += p.y;
            pcx += s->prev[i].x; pcy += s->prev[i].y;
        }
        cx /= downCount; cy /= downCount;
        pcx /= downCount; pcy /= downCount;

        double spread = 0, prevSpread = 0;
        for (int i = 0; i < s->n; i++) {
            if (!(mask & (1u << s->slot[i]))) continue;
            RCMFPoint p = RCMFSlotPoint(xs, ys, s->slot[i], S, L);
            spread += hypot(p.x - cx, p.y - cy);
            prevSpread += hypot(s->prev[i].x - pcx, s->prev[i].y - pcy);
        }
        spread = 2.0 * spread / downCount;
        prevSpread = 2.0 * prevSpread / downCount;

        // Rotation about the centroid, weighted by radius so a finger near the middle (whose angle
        // is noise) doesn't sway it. For two fingers this is exactly the pair's angle change.
        if (s->startSpread >= kRotateMinSpread && prevSpread >= kRotateMinSpread && spread >= kRotateMinSpread) {
            double num = 0, den = 0;
            for (int i = 0; i < s->n; i++) {
                if (!(mask & (1u << s->slot[i]))) continue;
                RCMFPoint p = RCMFSlotPoint(xs, ys, s->slot[i], S, L);
                double vx = p.x - cx, vy = p.y - cy;
                double pvx = s->prev[i].x - pcx, pvy = s->prev[i].y - pcy;
                double r = hypot(vx, vy), pr = hypot(pvx, pvy);
                if (r < kRotateMinRadius || pr < kRotateMinRadius) continue;
                double cross = pvx * vy - pvy * vx;
                double dot = pvx * vx + pvy * vy;
                double w = r * r;
                num += atan2(cross, dot) * w;
                den += w;
            }
            if (den > 0) s->cumAngle += num / den;
        }
        for (int i = 0; i < s->n; i++) {
            if (mask & (1u << s->slot[i])) s->prev[i] = RCMFSlotPoint(xs, ys, s->slot[i], S, L);
        }

        double dsumX = 0, dsumY = 0, avgMove = 0, minMove = DBL_MAX;
        double dxs[RCMF_MAX_FINGERS] = {0}, dys[RCMF_MAX_FINGERS] = {0}, moves[RCMF_MAX_FINGERS] = {0};
        for (int i = 0; i < s->n; i++) {
            if (!(mask & (1u << s->slot[i]))) continue;
            RCMFPoint p = RCMFSlotPoint(xs, ys, s->slot[i], S, L);
            dxs[i] = p.x - s->start[i].x;
            dys[i] = p.y - s->start[i].y;
            moves[i] = hypot(dxs[i], dys[i]);
            dsumX += dxs[i]; dsumY += dys[i]; avgMove += moves[i];
            if (moves[i] < minMove) minMove = moves[i];
        }
        dsumX /= downCount; dsumY /= downCount; avgMove /= downCount;
        double userDX = 0, userDY = 0;
        RCMFUserDelta(dsumX, dsumY, s->orientation, &userDX, &userDY);
        double ax = fabs(userDX), ay = fabs(userDY);

        // 1. Rotate (CW / CCW)
        if ((kinds & RCMFMaskAnyRotate) && fabs(s->cumAngle) >= kRotateMinAngleRad) {
            double absAngle = fabs(s->cumAngle);
            double avgSpread = 0.5 * (s->startSpread + spread);
            double rotArc = 0.5 * avgSpread * absAngle;
            double pinchDelta = fabs(spread - s->startSpread);
            double midDelta = hypot(cx - s->startCentroid.x, cy - s->startCentroid.y);
            if (rotArc >= pinchDelta * kRotatePinchRatio && rotArc >= midDelta * kRotateDriftRatio) {
                // In UIKit/HID y-down coords, a positive cross product is clockwise on screen.
                RCMFTrigger trig = (s->cumAngle > 0) ? RCMFTriggerRotateCW : RCMFTriggerRotateCCW;
                uint32_t bit = RCMFMaskBitForTrigger(trig);
                if ((kinds & bit) && (fire & bit)) {
                    s->phase = RCMFPhaseTriggered;
                    out.trigger = trig;
                    out.fingers = s->locked;
                    return out;
                }
            }
        }

        // 2. A bar slide owns its direction in its own zone
        bool topWanted = (kinds & RCMFMaskTopSlideDown) && s->barTop;
        bool bottomWanted = (kinds & RCMFMaskBottomSlideUp) && s->barBottom;
        if (topWanted && userDY > 10 && fabs(userDY) > fabs(userDX) * 0.9) {
            if (userDY >= cfg->topSlideDistance && (fire & RCMFMaskTopSlideDown)) {
                s->phase = RCMFPhaseTriggered;
                out.trigger = RCMFTriggerTopSlideDown;
                out.fingers = s->locked;
            }
            return out;
        }
        if (bottomWanted && userDY < -10 && fabs(userDY) > fabs(userDX) * 0.9) {
            if (userDY <= -cfg->bottomSlideDistance && (fire & RCMFMaskBottomSlideUp)) {
                s->phase = RCMFPhaseTriggered;
                out.trigger = RCMFTriggerBottomSlideUp;
                out.fingers = s->locked;
            }
            return out;
        }

        // 3. Swipe: the fingers move together, in one direction, without spreading or twisting
        if ((kinds & RCMFMaskAnySwipe) && minMove >= kSwipeMinFingerMove && fabs(s->cumAngle) < kSwipeMaxAngleRad) {
            double worstCos = 1.0;
            for (int i = 0; i < s->n; i++) {
                if (!(mask & (1u << s->slot[i])) || moves[i] <= 0) continue;
                for (int j = i + 1; j < s->n; j++) {
                    if (!(mask & (1u << s->slot[j])) || moves[j] <= 0) continue;
                    double cosAngle = (dxs[i] * dxs[j] + dys[i] * dys[j]) / (moves[i] * moves[j]);
                    if (cosAngle < worstCos) worstCos = cosAngle;
                }
            }
            double sepDelta = fabs(spread - s->startSpread);
            if (worstCos >= kSwipeMinCos && sepDelta <= kSwipeMaxSepRatio * avgMove) {
                RCMFTrigger trig = RCMFTriggerNone;
                if (ax >= kSwipeMinAvgMove && ax > ay * kSwipeAxisRatio) {
                    trig = (userDX > 0) ? RCMFTriggerSwipeRight : RCMFTriggerSwipeLeft;
                } else if (ay >= kSwipeMinAvgMove && ay > ax * kSwipeAxisRatio) {
                    trig = (userDY > 0) ? RCMFTriggerSwipeDown : RCMFTriggerSwipeUp;
                }
                if (trig != RCMFTriggerNone) {
                    if ((trig == RCMFTriggerSwipeDown && topWanted) ||
                        (trig == RCMFTriggerSwipeUp && bottomWanted)) {
                        s->phase = RCMFPhaseDisqualified;
                        return out;
                    }
                    uint32_t bit = RCMFMaskBitForTrigger(trig);
                    if ((kinds & bit) && (fire & bit)) {
                        s->phase = RCMFPhaseTriggered;
                        out.trigger = trig;
                        out.fingers = s->locked;
                        return out;
                    }
                }
            }
        }
        return out;
    }

    if (downCount > 0) {
        // Part of the chord lifted: only a tap can still come of it
        if (!s->tapEligible) s->phase = RCMFPhaseDisqualified;
        return out;
    }

    // Every finger is up
    RCMFTrigger result = RCMFTriggerNone;
    uint8_t fingers = s->locked;
    uint32_t kinds = cfg->kinds[s->locked];
    uint32_t fire = cfg->fire[s->locked];
    if (s->sawFullChord && (kinds & RCMFMaskTap) && (fire & RCMFMaskTap) && s->tapEligible) {
        double firstLift = DBL_MAX, lastLift = 0;
        bool movesOk = true;
        for (int i = 0; i < s->n; i++) {
            if (s->liftTime[i] != 0) {
                if (s->liftTime[i] < firstLift) firstLift = s->liftTime[i];
                if (s->liftTime[i] > lastLift) lastLift = s->liftTime[i];
            }
            if (s->maxMove[i] > kTapMaxMove) movesOk = false;
        }
        double liftGap = (firstLift != DBL_MAX) ? (lastLift - firstLift) : 0;
        if ((now - s->firstDownTime) <= kTapMaxDuration && liftGap <= kChordTapLiftMax && movesOk) {
            result = RCMFTriggerTap;
        }
    }
    RCMFReset(s);
    out.trigger = result;
    out.fingers = (result != RCMFTriggerNone) ? fingers : 0;
    return out;
}

#endif
