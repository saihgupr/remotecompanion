// clang -fobjc-arc -framework Foundation -I RemoteCompanion tools/test_widget_grid.m RemoteCompanion/RCWidgetGrid.m -o /tmp/twg && /tmp/twg
#import "RCWidgetGrid.h"

static int failed = 0;
#define CHECK(name, test) do { BOOL ok = (test); if (!ok) failed++; printf("%s  %s\n", ok ? "ok  " : "FAIL", name); } while (0)
#define C(c, r, w, h) @[@(c), @(r), @(w), @(h)]

// Every shown button on the grid, and no place used twice
static BOOL sound(NSArray *cells, NSInteger columns, NSInteger rows) {
    NSCountedSet *used = [NSCountedSet set];
    for (NSArray *raw in cells) {
        if (![raw count]) continue;
        RCWidgetCell c = RCWidgetCellFromArray(raw);
        if (!c.columns || c.column + c.columns > columns || c.row + c.rows > rows) return NO;
        for (NSInteger y = c.row; y < c.row + c.rows; y++) for (NSInteger x = c.column; x < c.column + c.columns; x++) [used addObject:@(y * 10 + x)];
    }
    for (id place in used) if ([used countForObject:place] > 1) return NO;
    return YES;
}

static NSInteger shown(NSArray *cells) {
    NSInteger n = 0;
    for (NSArray *c in cells) n += c.count > 0;
    return n;
}

int main(void) {
    @autoreleasepool {
        CHECK("in order", [RCWidgetCellsInOrder(5, 2, 2) isEqual:(@[C(0,0,1,1), C(1,0,1,1), C(0,1,1,1), C(1,1,1,1), @[]])]);
        CHECK("gaps stay", [RCWidgetCellsForPlaces(@[C(2,1,1,1), C(0,0,1,1)], 3, 2) isEqual:(@[C(2,1,1,1), C(0,0,1,1)])]);
        CHECK("without a place: the first free", [RCWidgetCellsForPlaces(@[@[], C(0,0,1,1)], 2, 2) isEqual:(@[C(1,0,1,1), C(0,0,1,1)])]);
        CHECK("same place twice", [RCWidgetCellsForPlaces(@[C(0,0,2,1), C(1,0,1,1)], 2, 2) isEqual:(@[C(0,0,2,1), C(0,1,1,1)])]);
        CHECK("off the grid comes back on it", [RCWidgetCellsForPlaces(@[C(3,0,1,1)], 2, 2) isEqual:(@[C(1,0,1,1)])]);
        CHECK("too wide", [RCWidgetCellsForPlaces(@[C(0,0,4,1), @[]], 2, 2) isEqual:(@[C(0,0,2,1), C(0,1,1,1)])]);
        CHECK("one off the grid doesn't push another", [RCWidgetCellsForPlaces(@[C(3,0,1,1), C(1,0,1,1)], 2, 1) isEqual:(@[C(0,0,1,1), C(1,0,1,1)])]);
        CHECK("nothing free", [RCWidgetCellsForPlaces(@[C(0,0,2,2), @[]], 2, 2) isEqual:(@[C(0,0,2,2), @[]])]);
        CHECK("unusable places", sound(RCWidgetCellsForPlaces(@[@"x", @[@1], C(-1,0,1,1), C(0,0,0,1), C(0,0,99,1), NSNull.null], 3, 2), 3, 2));

        NSArray *one = @[], *wide = @[@2, @1];
        CHECK("sizes: none is as in order", [RCWidgetCellsForSpans(@[one, one, one, one, one], 2, 2) isEqual:RCWidgetCellsInOrder(5, 2, 2)]);
        CHECK("sizes: the others follow", [RCWidgetCellsForSpans(@[wide, one, one], 4, 1) isEqual:(@[C(0,0,2,1), C(2,0,1,1), C(3,0,1,1)])]);
        CHECK("sizes: a large one down a row, the next fills the gap", [RCWidgetCellsForSpans(@[one, wide, one], 2, 2) isEqual:(@[C(0,0,1,1), C(0,1,2,1), C(1,0,1,1)])]);
        CHECK("sizes: the last one wider hides the one before", [RCWidgetCellsForSpans(@[one, one, one, wide], 4, 1) isEqual:(@[C(0,0,1,1), C(1,0,1,1), @[], C(2,0,2,1)])]);
        CHECK("sizes: too many large ones", [RCWidgetCellsForSpans(@[wide, wide, wide, one], 5, 1) isEqual:(@[C(0,0,2,1), C(2,0,2,1), C(4,0,1,1), @[]])]);
        CHECK("sizes: larger than the grid", [RCWidgetCellsForSpans(@[@[@6, @3], one], 3, 1) isEqual:(@[C(0,0,3,1), @[]])]);
        CHECK("sizes: unusable", [RCWidgetCellsForSpans(@[@"x", @[@1], @[@0, @1], NSNull.null], 4, 1) isEqual:RCWidgetCellsInOrder(4, 4, 1)]);

        NSArray *four = RCWidgetCellsInOrder(4, 2, 2);
        CHECK("swap", [RCWidgetCellsByMoving(four, 0, 1, 1, 2, 2) isEqual:(@[C(1,1,1,1), C(1,0,1,1), C(0,1,1,1), C(0,0,1,1)])]);
        CHECK("to a free place", [RCWidgetCellsByMoving(@[C(0,0,1,1), C(1,0,1,1)], 0, 1, 1, 2, 2) isEqual:(@[C(1,1,1,1), C(1,0,1,1)])]);
        CHECK("to the same place", [RCWidgetCellsByMoving(four, 2, 0, 1, 2, 2) isEqual:four]);
        NSArray *row = @[C(0,0,4,1), C(0,1,1,1), C(1,1,1,1), C(2,1,1,1), C(3,1,1,1)];
        NSArray *flipped = @[C(0,1,4,1), C(0,0,1,1), C(1,0,1,1), C(2,0,1,1), C(3,0,1,1)];
        CHECK("wide one down, the row up", [RCWidgetCellsByMoving(row, 0, 0, 1, 4, 2) isEqual:flipped]);
        CHECK("small one onto a wide one", [RCWidgetCellsByMoving(row, 2, 1, 0, 4, 2) isEqual:flipped]);
        CHECK("past the edge", [RCWidgetCellsByMoving(@[C(0,0,2,1)], 0, 9, 9, 4, 2) isEqual:(@[C(2,1,2,1)])]);
        CHECK("no room", RCWidgetCellsByMoving(@[C(0,0,2,2), C(2,0,1,2), C(2,2,1,1), C(0,2,2,1)], 1, 0, 0, 3, 3) == nil
              || sound(RCWidgetCellsByMoving(@[C(0,0,2,2), C(2,0,1,2), C(2,2,1,1), C(0,2,2,1)], 1, 0, 0, 3, 3), 3, 3));

        CHECK("wider, next one moves", [RCWidgetCellsByResizing(@[C(0,0,1,1), C(1,0,1,1)], 0, 2, 1, 2, 2) isEqual:(@[C(0,0,2,1), C(0,1,1,1)])]);
        CHECK("wider, the row moves over", [RCWidgetCellsByResizing(@[C(0,0,1,1), C(1,0,1,1), C(2,0,2,1)], 0, 2, 1, 5, 1) isEqual:(@[C(0,0,2,1), C(2,0,1,1), C(3,0,2,1)])]);
        CHECK("wider into a gap, the next stays", [RCWidgetCellsByResizing(@[C(0,0,1,1), C(2,0,1,1)], 0, 2, 1, 4, 1) isEqual:(@[C(0,0,2,1), C(2,0,1,1)])]);
        CHECK("higher, the column moves down", [RCWidgetCellsByResizing(@[C(0,0,1,1), C(0,1,1,1), C(1,1,1,1)], 0, 1, 2, 2, 3) isEqual:(@[C(0,0,1,2), C(0,2,1,1), C(1,1,1,1)])]);
        CHECK("wider at the edge grows left", [RCWidgetCellsByResizing(@[C(1,0,1,1)], 0, 2, 1, 2, 2) isEqual:(@[C(0,0,2,1)])]);
        NSArray *grown = RCWidgetCellsByResizing(four, 0, 2, 1, 2, 2);
        CHECK("wider when full hides one", shown(grown) == 3 && sound(grown, 2, 2));
        NSArray *shrunk = RCWidgetCellsForPlaces(RCWidgetCellsByResizing(grown, 0, 1, 1, 2, 2), 2, 2);
        CHECK("and it's back when narrower", [shrunk isEqual:four]);

        CHECK("free places", [RCWidgetFreeCells(@[C(0,0,2,1), @[]], 2, 2) isEqual:(@[C(0,1,1,1), C(1,1,1,1)])]);
        CHECK("at a place", RCWidgetIndexAtPlace(row, 3, 0) == 0 && RCWidgetIndexAtPlace(row, 3, 1) == 4 && RCWidgetIndexAtPlace(@[@[]], 0, 0) == NSNotFound);

        // Any order of moves and sizes leaves a sound layout, and a move never hides a button
        srandom(7);
        BOOL allSound = YES, noneLost = YES, stable = YES;
        for (int round = 0; round < 3000; round++) {
            NSInteger columns = 1 + random() % 6, rows = 1 + random() % 6, count = 1 + random() % 12;
            NSArray *cells = RCWidgetCellsInOrder(count, columns, rows);
            for (int step = 0; step < 12; step++) {
                NSInteger index = random() % count, before = shown(cells);
                if (random() % 2) {
                    NSArray *after = RCWidgetCellsByMoving(cells, index, random() % 7, random() % 7, columns, rows);
                    if (after && shown(after) != before) noneLost = NO;
                    cells = after ?: cells;
                } else {
                    cells = RCWidgetCellsByResizing(cells, index, 1 + random() % 6, 1 + random() % 6, columns, rows);
                }
                if (!sound(cells, columns, rows)) allSound = NO;
                cells = RCWidgetCellsForPlaces(cells, columns, rows);
                if (!sound(cells, columns, rows)) allSound = NO;
                if (![RCWidgetCellsForPlaces(cells, columns, rows) isEqual:cells]) stable = NO;
            }
        }
        BOOL spansSound = YES, filled = YES;
        for (int round = 0; round < 20000; round++) {
            NSInteger columns = 1 + random() % 6, rows = 1 + random() % 6, count = 1 + random() % 12;
            NSMutableArray *spans = [NSMutableArray array];
            for (NSInteger i = 0; i < count; i++) [spans addObject:random() % 2 ? @[] : @[@(1 + random() % 6), @(1 + random() % 6)]];
            NSArray *cells = RCWidgetCellsForSpans(spans, columns, rows);
            if ((NSInteger)cells.count != count || !sound(cells, columns, rows)) spansSound = NO;
            if (shown(cells) < count && RCWidgetFreeCells(cells, columns, rows).count) filled = NO;
        }
        CHECK("20000 sizes: sound", spansSound);
        CHECK("20000 sizes: none hidden while a place is free", filled);
        CHECK("36000 changes: sound", allSound);
        CHECK("36000 changes: moves hide nothing", noneLost);
        CHECK("saved places come back the same", stable);
        printf(failed ? "%d failed\n" : "all passed\n", failed);
    }
    return failed != 0;
}
