#import "RCWidgetStackViewController.h"
#import "RCConfigManager.h"
#import "RCWidgetStore.h"

typedef NS_ENUM(NSInteger, RCStackSection) { SectionStack, SectionMore };

@implementation RCWidgetStackViewController {
    NSInteger _slot;
    NSMutableArray<NSNumber *> *_stack, *_more;
    NSDictionary<NSNumber *, NSDictionary *> *_slots;
}

- (instancetype)initWithSlot:(NSInteger)slot stack:(NSArray<NSNumber *> *)stack {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (!self) return nil;
    _slot = slot;
    _stack = [stack mutableCopy];
    _more = [NSMutableArray array];
    NSMutableDictionary *slots = [NSMutableDictionary dictionary];
    for (NSDictionary *entry in [RCWidgetStore addedSlotsInWidgets:[RCWidgetStore normalizedWidgetsConfig:[RCConfigManager sharedManager].widgetsConfig]]) {
        slots[entry[@"slot"]] = entry;
        if (![stack containsObject:entry[@"slot"]]) [_more addObject:entry[@"slot"]];
    }
    _slots = slots;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Control Center Stack";
    RCConfigManager *cm = [RCConfigManager sharedManager];
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.view.backgroundColor = [cm tweakColorForKey:@"mainBackground" defaultVal:0.09];
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
    self.tableView.allowsSelectionDuringEditing = YES;
    self.editing = YES;
}

- (NSMutableArray<NSNumber *> *)numbersInSection:(NSInteger)section {
    return section == SectionStack ? _stack : _more;
}

- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[self numbersInSection:section].count;
}

- (NSString *)tableView:(__unused UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == SectionStack) return @"In This Stack";
    return _more.count ? @"More Widgets" : nil;
}

- (NSString *)tableView:(__unused UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == SectionMore) return _slots.count < 2 ? @"Add another widget in Settings > Widgets first." : nil;
    return @"Swipe sideways in Control Center to change the widget. They all have the same size.";
}

- (UITableViewCell *)tableView:(__unused UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *slot = _slots[[self numbersInSection:indexPath.section][(NSUInteger)indexPath.row]];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.backgroundColor = [[RCConfigManager sharedManager] tweakColorForKey:@"blockBackground" defaultVal:0.12];
    cell.textLabel.text = [slot[@"title"] length] ? slot[@"title"] : [RCWidgetStore defaultTitleForSlot:[slot[@"slot"] integerValue]];
    return cell;
}

- (UITableViewCellEditingStyle)tableView:(__unused UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == SectionMore) return UITableViewCellEditingStyleInsert;
    return _stack[(NSUInteger)indexPath.row].integerValue == _slot ? UITableViewCellEditingStyleNone : UITableViewCellEditingStyleDelete;
}

- (NSString *)tableView:(__unused UITableView *)tableView titleForDeleteConfirmationButtonForRowAtIndexPath:(__unused NSIndexPath *)indexPath {
    return @"Remove";
}

- (void)tableView:(__unused UITableView *)tableView commitEditingStyle:(__unused UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {
    [self moveRowAtIndexPath:indexPath];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == SectionMore) [self moveRowAtIndexPath:indexPath];
}

// To the other section
- (void)moveRowAtIndexPath:(NSIndexPath *)indexPath {
    BOOL adding = indexPath.section == SectionMore;
    NSMutableArray<NSNumber *> *from = [self numbersInSection:indexPath.section], *to = adding ? _stack : _more;
    NSNumber *number = from[(NSUInteger)indexPath.row];
    [from removeObjectAtIndex:(NSUInteger)indexPath.row];
    [to addObject:number];
    if (!adding) [to sortUsingSelector:@selector(compare:)];
    if (self.onChange) self.onChange(_stack);
    [self.tableView reloadSections:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 2)] withRowAnimation:UITableViewRowAnimationFade];
}

- (BOOL)tableView:(__unused UITableView *)tableView canMoveRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == SectionStack && _stack.count > 1;
}

- (NSIndexPath *)tableView:(__unused UITableView *)tableView targetIndexPathForMoveFromRowAtIndexPath:(__unused NSIndexPath *)from toProposedIndexPath:(NSIndexPath *)to {
    return to.section == SectionStack ? to : [NSIndexPath indexPathForRow:(NSInteger)_stack.count - 1 inSection:SectionStack];
}

- (void)tableView:(__unused UITableView *)tableView moveRowAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to {
    NSNumber *number = _stack[(NSUInteger)from.row];
    [_stack removeObjectAtIndex:(NSUInteger)from.row];
    [_stack insertObject:number atIndex:(NSUInteger)to.row];
    if (self.onChange) self.onChange(_stack);
}

@end
