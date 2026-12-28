// clang -fobjc-arc -framework Foundation -I Tweak tools/test_widget_places.m Tweak/RCWidgetPlaces.m -o /tmp/twp && /tmp/twp
#import "RCWidgetPlaces.h"

void SRLogMin(NSString *format, ...) {}

static int failed = 0;
#define CHECK(name, test) do { BOOL ok = (test); if (!ok) failed++; printf("%s  %s\n", ok ? "ok  " : "FAIL", name); } while (0)

static NSDictionary *widget(NSString *name, BOOL ours, NSString *size) {
    return @{ @"elementType": @"widget", @"iconType": @"custom", @"gridSize": size, @"displayIdentifier": [@"d-" stringByAppendingString:name],
              @"uniqueIdentifier": name, @"bundleIdentifier": ours ? @"com.saihgupr.remotecompanion.widget" : @"com.other.widget" };
}
static NSDictionary *stack(NSString *name, NSArray *elements) {
    return @{ @"iconType": @"custom", @"gridSize": @"small", @"displayIdentifier": name, @"elements": elements };
}
static NSDictionary *layout(NSArray *pages, NSArray *ids, NSArray *today) {
    return @{ @"iconLists": pages, @"listUniqueIdentifiers": ids, @"today": today, @"buttonBar": @[@"phone"] };
}

int main(void) {
    @autoreleasepool {
        NSDictionary *a = widget(@"a", YES, @"small"), *b = widget(@"b", YES, @"medium"), *x = widget(@"x", NO, @"small");
        NSArray *ids = @[@"p1", @"p2"];
        NSDictionary *before = layout(@[@[@"app1", a, @"app2", b, @"app3"], @[@"app4", x]], ids, @[x, a]);
        NSDictionary *dropped = layout(@[@[@"app1", @"app2", @"app3"], @[@"app4", x]], ids, @[x]);
        CHECK("back exactly as it was", [RCWidgetPlacesMerged(dropped, layout(before[@"iconLists"], ids, @[x])) isEqual:layout(before[@"iconLists"], ids, @[x])]);
        CHECK("nothing missing", RCWidgetPlacesMerged(before, before) == nil);
        CHECK("none of ours before", RCWidgetPlacesMerged(dropped, dropped) == nil);
        CHECK("Today View", [RCWidgetPlacesMerged(layout(@[@[@"app1"]], @[@"p1"], @[x]), layout(@[@[@"app1"]], @[@"p1"], @[x, a]))[@"today"] isEqual:(@[x, a])]);
        CHECK("only ours come back", [RCWidgetPlacesMerged(layout(@[@[]], @[@"p1"], @[]), layout(@[@[x, a, @"gone"]], @[@"p1"], @[]))[@"iconLists"] isEqual:(@[@[a]])]);
        CHECK("pages swapped", [RCWidgetPlacesMerged(layout(@[@[@"app4"], @[@"app1"]], @[@"p2", @"p1"], @[]), layout(@[@[a, @"app1"], @[@"app4"]], ids, @[]))[@"iconLists"] isEqual:(@[@[@"app4"], @[a, @"app1"]])]);
        NSDictionary *own = RCWidgetPlacesMerged(layout(@[@[@"app1"]], @[@"p1"], @[]), layout(@[@[@"app1"], @[a]], ids, @[]));
        CHECK("its own page", [own[@"iconLists"] isEqual:(@[@[@"app1"], @[a]])] && [own[@"listUniqueIdentifiers"] isEqual:ids]);
        NSMutableArray *full = [NSMutableArray array];
        for (int i = 0; i < 22; i++) [full addObject:[NSString stringWithFormat:@"app%d", i]];
        CHECK("no room left", RCWidgetPlacesMerged(layout(@[full], @[@"p1"], @[]), layout(@[@[a, @"app1"]], @[@"p1"], @[])) == nil);
        NSArray *twenty = [full subarrayWithRange:NSMakeRange(0, 20)];
        CHECK("just enough room", [[RCWidgetPlacesMerged(layout(@[twenty], @[@"p1"], @[]), layout(@[[@[a] arrayByAddingObjectsFromArray:twenty]], @[@"p1"], @[]))[@"iconLists"] firstObject] count] == 21);
        NSDictionary *s = stack(@"s", @[x, a]);
        CHECK("stack that lost ours", [RCWidgetPlacesMerged(layout(@[@[stack(@"s", @[x])]], @[@"p1"], @[]), layout(@[@[s]], @[@"p1"], @[]))[@"iconLists"] isEqual:(@[@[s]])]);
        NSMutableDictionary *single = [x mutableCopy];
        single[@"displayIdentifier"] = @"s";
        CHECK("stack that became one widget", [RCWidgetPlacesMerged(layout(@[@[single]], @[@"p1"], @[]), layout(@[@[s]], @[@"p1"], @[]))[@"iconLists"] isEqual:(@[@[s]])]);
        NSDictionary *y = widget(@"y", NO, @"small"), *z = widget(@"z", NO, @"small");
        CHECK("stack got another one", [RCWidgetPlacesMerged(layout(@[@[stack(@"s", @[x, y])]], @[@"p1"], @[]), layout(@[@[s]], @[@"p1"], @[]))[@"iconLists"] isEqual:(@[@[stack(@"s", @[x, a, y])]])]);
        CHECK("stack lost another one", [RCWidgetPlacesMerged(layout(@[@[stack(@"s", @[x, y])]], @[@"p1"], @[]), layout(@[@[stack(@"s", @[z, a, x, y])]], @[@"p1"], @[]))[@"iconLists"] isEqual:(@[@[stack(@"s", @[x, a, y])]])]);
        NSMutableArray *ten = [NSMutableArray array];
        for (int i = 0; i < 10; i++) [ten addObject:widget([NSString stringWithFormat:@"w%d", i], NO, @"small")];
        CHECK("stack is full", RCWidgetPlacesMerged(layout(@[@[stack(@"s", ten)]], @[@"p1"], @[]), layout(@[@[s]], @[@"p1"], @[])) == nil);
        CHECK("stack is complete", RCWidgetPlacesMerged(layout(@[@[stack(@"s", @[a, x])]], @[@"p1"], @[]), layout(@[@[s]], @[@"p1"], @[])) == nil);
        CHECK("stack removed meanwhile", RCWidgetPlacesMerged(layout(@[@[@"app1"]], @[@"p1"], @[]), layout(@[@[s]], @[@"p1"], @[])) == nil);
        CHECK("damaged files", RCWidgetPlacesMerged(nil, before) == nil && RCWidgetPlacesMerged((id)@[], before) == nil && RCWidgetPlacesMerged(dropped, nil) == nil);
    }
    printf(failed ? "%d failed\n" : "all passed\n", failed);
    return failed != 0;
}
