#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Where the buttons of a widget go on its grid. A button's cell is @[column, row, columns, rows], from the
// top left, and @[] is a button that isn't shown.
typedef struct {
    NSInteger column, row, columns, rows; // columns and rows it covers: 0 when it isn't shown
} RCWidgetCell;

typedef NSArray<NSNumber *> RCWidgetCellArray;

RCWidgetCell RCWidgetCellFromArray(id _Nullable raw);
RCWidgetCellArray *RCWidgetCellToArray(RCWidgetCell cell);

// One place each, in order: those past the last place aren't shown
NSArray<RCWidgetCellArray *> *RCWidgetCellsInOrder(NSInteger count, NSInteger columns, NSInteger rows);

// In order too, each in its size: @[columns, rows], or @[] for a single place. When they don't all fit,
// the last ones with a single place aren't shown, so that a larger one keeps its size.
NSArray<RCWidgetCellArray *> *RCWidgetCellsForSpans(NSArray *spans, NSInteger columns, NSInteger rows);

// From the saved places. A button without one, or whose place is taken or off the grid, takes the first
// free one, in its size if that fits and else in a single place.
NSArray<RCWidgetCellArray *> *RCWidgetCellsForPlaces(NSArray *places, NSInteger columns, NSInteger rows);

// With a button moved. The ones it lands on take its former place, or the first free one, and keep their
// size. nil when they don't fit.
NSArray<RCWidgetCellArray *> *_Nullable RCWidgetCellsByMoving(NSArray<RCWidgetCellArray *> *cells, NSInteger index, NSInteger column, NSInteger row, NSInteger columns, NSInteger rows);

// With a button's size changed. The ones in its way move over, or go elsewhere, or aren't shown when
// nothing is free.
NSArray<RCWidgetCellArray *> *RCWidgetCellsByResizing(NSArray<RCWidgetCellArray *> *cells, NSInteger index, NSInteger wide, NSInteger high, NSInteger columns, NSInteger rows);

// The empty places, one by one
NSArray<RCWidgetCellArray *> *RCWidgetFreeCells(NSArray<RCWidgetCellArray *> *cells, NSInteger columns, NSInteger rows);

// The button at a place, or NSNotFound
NSInteger RCWidgetIndexAtPlace(NSArray<RCWidgetCellArray *> *cells, NSInteger column, NSInteger row);

NS_ASSUME_NONNULL_END
