#import "RCWidgetGrid.h"

static const NSInteger kMostPlaces = 8; // in a row or column: a grid is a bit for each place

RCWidgetCell RCWidgetCellFromArray(id raw) {
    RCWidgetCell none = {0, 0, 0, 0};
    if (![raw isKindOfClass:[NSArray class]] || [raw count] != 4) return none;
    NSInteger numbers[4];
    for (NSUInteger i = 0; i < 4; i++) {
        if (![raw[i] respondsToSelector:@selector(integerValue)]) return none;
        numbers[i] = [raw[i] integerValue];
        if (numbers[i] < (i < 2 ? 0 : 1) || numbers[i] > kMostPlaces) return none;
    }
    return (RCWidgetCell){numbers[0], numbers[1], numbers[2], numbers[3]};
}

RCWidgetCellArray *RCWidgetCellToArray(RCWidgetCell cell) {
    return cell.columns > 0 ? @[@(cell.column), @(cell.row), @(cell.columns), @(cell.rows)] : @[];
}

static BOOL onGrid(RCWidgetCell cell, NSInteger columns, NSInteger rows) {
    return cell.columns > 0 && cell.column >= 0 && cell.row >= 0 && cell.column + cell.columns <= columns && cell.row + cell.rows <= rows;
}

static uint64_t placesOf(RCWidgetCell cell) {
    uint64_t places = 0;
    for (NSInteger row = cell.row; row < cell.row + cell.rows; row++) {
        for (NSInteger column = cell.column; column < cell.column + cell.columns; column++) places |= 1ULL << (row * kMostPlaces + column);
    }
    return places;
}

// The cell brought onto the grid, smaller if it has to be
static RCWidgetCell fitted(RCWidgetCell cell, NSInteger columns, NSInteger rows) {
    cell.columns = MIN(cell.columns, columns);
    cell.rows = MIN(cell.rows, rows);
    cell.column = MAX(0, MIN(cell.column, columns - cell.columns));
    cell.row = MAX(0, MIN(cell.row, rows - cell.rows));
    return cell;
}

static BOOL findFree(RCWidgetCell *cell, uint64_t taken, NSInteger columns, NSInteger rows) {
    for (NSInteger row = 0; row + cell->rows <= rows; row++) {
        for (NSInteger column = 0; column + cell->columns <= columns; column++) {
            RCWidgetCell there = {column, row, cell->columns, cell->rows};
            if (placesOf(there) & taken) continue;
            *cell = there;
            return YES;
        }
    }
    return NO;
}

NSArray<RCWidgetCellArray *> *RCWidgetCellsInOrder(NSInteger count, NSInteger columns, NSInteger rows) {
    NSMutableArray *cells = [NSMutableArray array];
    for (NSInteger i = 0; i < count; i++) {
        [cells addObject:i < columns * rows ? @[@(i % columns), @(i / columns), @1, @1] : @[]];
    }
    return cells;
}

NSArray<RCWidgetCellArray *> *RCWidgetCellsForSpans(NSArray *spans, NSInteger columns, NSInteger rows) {
    NSMutableArray<NSNumber *> *single = [NSMutableArray array]; // the ones that give way, last one first
    NSMutableArray *sizes = [NSMutableArray array];
    for (NSUInteger i = 0; i < spans.count; i++) {
        BOOL given = [spans[i] isKindOfClass:[NSArray class]] && [spans[i] count] == 2;
        RCWidgetCell cell = given ? RCWidgetCellFromArray(@[@0, @0, spans[i][0], spans[i][1]]) : (RCWidgetCell){0, 0, 1, 1};
        if (!cell.columns) cell = (RCWidgetCell){0, 0, 1, 1};
        cell = fitted(cell, columns, rows);
        if (cell.columns * cell.rows == 1) [single addObject:@(i)];
        [sizes addObject:RCWidgetCellToArray(cell)];
    }
    NSMutableIndexSet *left = [NSMutableIndexSet indexSet];
    NSMutableArray *cells = [NSMutableArray array];
    uint64_t taken = 0;
    BOOL largeOnesFit = NO;
    while (!largeOnesFit) {
        [cells removeAllObjects];
        taken = 0;
        largeOnesFit = YES;
        for (NSUInteger i = 0; i < sizes.count; i++) {
            RCWidgetCell cell = RCWidgetCellFromArray(sizes[i]);
            BOOL found = ![left containsIndex:i] && findFree(&cell, taken, columns, rows);
            if (found) taken |= placesOf(cell);
            else if (cell.columns * cell.rows > 1) largeOnesFit = NO;
            [cells addObject:found ? RCWidgetCellToArray(cell) : @[]];
        }
        if (largeOnesFit || !single.count) break;
        [left addIndex:single.lastObject.unsignedIntegerValue];
        [single removeLastObject];
    }
    // What's still free goes to the ones left over
    for (NSUInteger i = 0; i < cells.count; i++) {
        RCWidgetCell cell = {0, 0, 1, 1};
        if ([cells[i] count] || !findFree(&cell, taken, columns, rows)) continue;
        taken |= placesOf(cell);
        cells[i] = RCWidgetCellToArray(cell);
    }
    return cells;
}

NSArray<RCWidgetCellArray *> *RCWidgetCellsForPlaces(NSArray *places, NSInteger columns, NSInteger rows) {
    NSMutableArray *cells = [NSMutableArray array];
    uint64_t taken = 0;
    for (id place in places) {
        RCWidgetCell cell = RCWidgetCellFromArray(place);
        BOOL fits = onGrid(cell, columns, rows) && !(placesOf(cell) & taken);
        if (fits) taken |= placesOf(cell);
        [cells addObject:fits ? RCWidgetCellToArray(cell) : @[]];
    }
    for (NSUInteger i = 0; i < cells.count; i++) {
        if ([cells[i] count]) continue;
        RCWidgetCell cell = RCWidgetCellFromArray(places[i]);
        if (!cell.columns) cell = (RCWidgetCell){0, 0, 1, 1};
        cell = fitted(cell, columns, rows);
        if ((placesOf(cell) & taken) && !findFree(&cell, taken, columns, rows)) {
            cell.columns = cell.rows = 1;
            if (!findFree(&cell, taken, columns, rows)) continue;
        }
        taken |= placesOf(cell);
        cells[i] = RCWidgetCellToArray(cell);
    }
    return cells;
}

static NSArray<RCWidgetCellArray *> *moved(NSArray<RCWidgetCellArray *> *cells, NSInteger index, RCWidgetCell to, NSInteger columns, NSInteger rows) {
    RCWidgetCell from = RCWidgetCellFromArray(cells[(NSUInteger)index]);
    uint64_t taken = placesOf(to);
    NSMutableArray *after = [cells mutableCopy];
    after[(NSUInteger)index] = RCWidgetCellToArray(to);
    NSMutableIndexSet *inTheWay = [NSMutableIndexSet indexSet];
    for (NSUInteger i = 0; i < cells.count; i++) {
        RCWidgetCell cell = RCWidgetCellFromArray(cells[i]);
        if ((NSInteger)i == index || !cell.columns) continue;
        if (placesOf(cell) & placesOf(to)) [inTheWay addIndex:i];
        else taken |= placesOf(cell);
    }
    __block BOOL fit = YES;
    __block uint64_t used = taken;
    [inTheWay enumerateIndexesUsingBlock:^(NSUInteger i, BOOL *stop) {
        RCWidgetCell cell = RCWidgetCellFromArray(cells[i]);
        // Where it was, seen from the moved one, as in a swap
        RCWidgetCell swapped = cell;
        swapped.column += from.column - to.column;
        swapped.row += from.row - to.row;
        if (onGrid(swapped, columns, rows) && !(placesOf(swapped) & used)) cell = swapped;
        else if (!findFree(&cell, used, columns, rows)) { fit = NO; *stop = YES; return; }
        used |= placesOf(cell);
        after[i] = RCWidgetCellToArray(cell);
    }];
    return fit ? after : nil;
}

NSArray<RCWidgetCellArray *> *RCWidgetCellsByMoving(NSArray<RCWidgetCellArray *> *cells, NSInteger index, NSInteger column, NSInteger row, NSInteger columns, NSInteger rows) {
    RCWidgetCell from = RCWidgetCellFromArray(cells[(NSUInteger)index]);
    if (!from.columns) return nil;
    RCWidgetCell to = fitted((RCWidgetCell){MAX(0, column), MAX(0, row), from.columns, from.rows}, columns, rows);
    NSArray *after = moved(cells, index, to, columns, rows);
    if (after) return after;
    // Onto a larger one that can't go where this one was: that one moves over here instead
    NSInteger other = RCWidgetIndexAtPlace(cells, to.column, to.row);
    if (other == NSNotFound || other == index) return nil;
    RCWidgetCell larger = RCWidgetCellFromArray(cells[(NSUInteger)other]);
    larger.column = from.column;
    larger.row = from.row;
    return moved(cells, other, fitted(larger, columns, rows), columns, rows);
}

// The button at its new size, with the ones in its way moved over to the right or down, in their order.
// nil when they don't fit.
static NSArray<RCWidgetCellArray *> *pushed(NSArray<RCWidgetCellArray *> *cells, NSInteger index, RCWidgetCell cell, BOOL right, NSInteger columns, NSInteger rows) {
    NSMutableArray<NSNumber *> *others = [NSMutableArray array];
    for (NSUInteger i = 0; i < cells.count; i++) if ((NSInteger)i != index && [cells[i] count]) [others addObject:@(i)];
    [others sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        return [cells[a.unsignedIntegerValue][right ? 0 : 1] compare:cells[b.unsignedIntegerValue][right ? 0 : 1]];
    }];
    NSMutableArray *after = [cells mutableCopy];
    after[(NSUInteger)index] = RCWidgetCellToArray(cell);
    uint64_t taken = placesOf(cell);
    for (NSNumber *i in others) {
        RCWidgetCell other = RCWidgetCellFromArray(cells[i.unsignedIntegerValue]);
        while (onGrid(other, columns, rows) && (placesOf(other) & taken)) {
            if (right) other.column++;
            else other.row++;
        }
        if (!onGrid(other, columns, rows)) return nil;
        taken |= placesOf(other);
        after[i.unsignedIntegerValue] = RCWidgetCellToArray(other);
    }
    return after;
}

NSArray<RCWidgetCellArray *> *RCWidgetCellsByResizing(NSArray<RCWidgetCellArray *> *cells, NSInteger index, NSInteger wide, NSInteger high, NSInteger columns, NSInteger rows) {
    RCWidgetCell cell = RCWidgetCellFromArray(cells[(NSUInteger)index]);
    if (!cell.columns) return cells;
    BOOL wider = wide > cell.columns, higher = high > cell.rows;
    cell.columns = MAX(1, wide);
    cell.rows = MAX(1, high);
    cell = fitted(cell, columns, rows);
    NSArray *movedOver = wider || higher ? pushed(cells, index, cell, wider, columns, rows) : nil;
    if (movedOver) return movedOver;
    uint64_t taken = placesOf(cell);
    NSMutableArray *after = [cells mutableCopy];
    after[(NSUInteger)index] = RCWidgetCellToArray(cell);
    NSMutableArray<NSNumber *> *inTheWay = [NSMutableArray array];
    for (NSUInteger i = 0; i < cells.count; i++) {
        RCWidgetCell other = RCWidgetCellFromArray(cells[i]);
        if ((NSInteger)i == index || !other.columns) continue;
        if (placesOf(other) & placesOf(cell)) [inTheWay addObject:@(i)];
        else taken |= placesOf(other);
    }
    for (NSNumber *i in inTheWay) {
        RCWidgetCell other = RCWidgetCellFromArray(cells[i.unsignedIntegerValue]);
        BOOL found = findFree(&other, taken, columns, rows);
        if (!found) {
            other.columns = other.rows = 1;
            found = findFree(&other, taken, columns, rows);
        }
        if (found) taken |= placesOf(other);
        after[i.unsignedIntegerValue] = found ? RCWidgetCellToArray(other) : @[];
    }
    return after;
}

NSArray<RCWidgetCellArray *> *RCWidgetFreeCells(NSArray<RCWidgetCellArray *> *cells, NSInteger columns, NSInteger rows) {
    uint64_t taken = 0;
    for (NSArray *cell in cells) taken |= placesOf(RCWidgetCellFromArray(cell));
    NSMutableArray *free = [NSMutableArray array];
    for (NSInteger i = 0; i < columns * rows; i++) {
        RCWidgetCell cell = {i % columns, i / columns, 1, 1};
        if (!(placesOf(cell) & taken)) [free addObject:RCWidgetCellToArray(cell)];
    }
    return free;
}

NSInteger RCWidgetIndexAtPlace(NSArray<RCWidgetCellArray *> *cells, NSInteger column, NSInteger row) {
    uint64_t place = placesOf((RCWidgetCell){column, row, 1, 1});
    for (NSUInteger i = 0; i < cells.count; i++) {
        if (placesOf(RCWidgetCellFromArray(cells[i])) & place) return (NSInteger)i;
    }
    return NSNotFound;
}
