#import "RCLocationTriggerViewController.h"
#import "RCStrings.h"
#import "RCConfigManager.h"
#import "RCActionsViewController.h"
#import <MapKit/MapKit.h>
#import <CoreLocation/CoreLocation.h>

static NSString *const kRCArrivePrefix = @"loc_arrive_";
static NSString *const kRCLeavePrefix = @"loc_leave_";
// The slider runs from 100 m to 100 km; a typed distance can go up to the most iOS will watch
static const double kRCRadiusMin = 100, kRCRadiusDefault = 200, kRCSliderMax = 100000;

static double RCRadiusMax(void) {
    static double most;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        most = [CLLocationManager new].maximumRegionMonitoringDistance; // read once: it doesn't change
        if (most <= kRCRadiusMin) most = 400000;
    });
    return most;
}

static double RCClampRadius(double meters) {
    return MAX(kRCRadiusMin, MIN(RCRadiusMax(), meters));
}

// Miles or kilometres, as the phone's region uses
static NSString *RCDistanceText(double meters) {
    static MKDistanceFormatter *formatter;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        formatter = [[MKDistanceFormatter alloc] init];
        formatter.unitStyle = MKDistanceFormatterUnitStyleAbbreviated;
    });
    return [formatter stringFromDistance:meters];
}

static BOOL RCUsesMiles(void) {
    return ![[NSLocale currentLocale] usesMetricSystem];
}

#pragma mark - Search Places

// Search Places: its own screen, the field ready to type in. Before typing it offers the phone's
// own spot, the places other Location triggers use and what's nearby; while typing, Apple Maps'
// suggestions; Return takes the best match.
@interface RCPlaceSearchViewController : UITableViewController <MKLocalSearchCompleterDelegate, UISearchResultsUpdating, UISearchBarDelegate>
@property (nonatomic, assign) CLLocationCoordinate2D around;
// A place picked: where, what it's called and (from another trigger) its nickname and distance
@property (nonatomic, copy) void (^onPick)(CLLocationCoordinate2D coordinate, NSString *label, NSDictionary *saved);
@property (nonatomic, copy) void (^onPickCurrentLocation)(void);

@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, strong) MKLocalSearchCompleter *completer;
@property (nonatomic, copy) NSArray<MKLocalSearchCompletion *> *results;
@property (nonatomic, copy) NSArray<NSDictionary *> *savedPlaces;
@property (nonatomic, copy) NSArray<MKMapItem *> *nearby;
@property (nonatomic, copy) NSString *query;
@property (nonatomic, assign) BOOL focused;
@end

@implementation RCPlaceSearchViewController

// Each place another Location trigger uses, once (arriving at and leaving one place share it)
static NSArray<NSDictionary *> *RCSavedPlaces(void) {
    RCConfigManager *config = [RCConfigManager sharedManager];
    NSMutableArray *places = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (NSString *key in [config allConfiguredTriggerKeys]) {
        if (![key hasPrefix:kRCArrivePrefix] && ![key hasPrefix:kRCLeavePrefix]) continue;
        NSDictionary *place = [config triggerDataForKey:key][@"place"];
        if (![place isKindOfClass:[NSDictionary class]] || !place[@"latitude"]) continue;
        NSString *identity = [NSString stringWithFormat:@"%.5f,%.5f", [place[@"latitude"] doubleValue], [place[@"longitude"] doubleValue]];
        if ([seen containsObject:identity]) continue;
        [seen addObject:identity];
        [places addObject:place];
    }
    [places sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [[a[@"name"] description] localizedStandardCompare:[b[@"name"] description]];
    }];
    return places;
}

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = RCLocalized(@"Search Places");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UIColor *bg = [cm tweakColorForKey:@"mainBackground" defaultVal:0.09];
    self.view.backgroundColor = bg;
    self.tableView.backgroundColor = bg;
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;

    self.completer = [[MKLocalSearchCompleter alloc] init];
    self.completer.delegate = self;
    self.results = @[];
    self.query = @"";
    self.savedPlaces = RCSavedPlaces();

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = RCLocalized(@"Search Places");
    self.searchController.searchBar.delegate = self;
    self.navigationItem.searchController = self.searchController;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;

    [self findNearby];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.focused) return;
    self.focused = YES;
    // Ready to type, as the screen opens for that
    self.searchController.active = YES;
    dispatch_async(dispatch_get_main_queue(), ^{ [self.searchController.searchBar becomeFirstResponder]; });
}

- (void)findNearby {
    CLLocationCoordinate2D center = self.around;
    if (!CLLocationCoordinate2DIsValid(center) || (center.latitude == 0 && center.longitude == 0)) return;
    MKLocalPointsOfInterestRequest *request = [[MKLocalPointsOfInterestRequest alloc] initWithCenterCoordinate:center radius:1500];
    __weak typeof(self) weakSelf = self;
    [[[MKLocalSearch alloc] initWithPointsOfInterestRequest:request] startWithCompletionHandler:^(MKLocalSearchResponse *response, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        CLLocation *from = [[CLLocation alloc] initWithLatitude:center.latitude longitude:center.longitude];
        // Nearest first, a screenful at most
        NSArray *items = [response.mapItems sortedArrayUsingComparator:^NSComparisonResult(MKMapItem *a, MKMapItem *b) {
            return [@([a.placemark.location distanceFromLocation:from]) compare:@([b.placemark.location distanceFromLocation:from])];
        }];
        self.nearby = [items subarrayWithRange:NSMakeRange(0, MIN(items.count, (NSUInteger)15))];
        if (![self typing]) [self.tableView reloadData];
    }];
}

#pragma mark Typing

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    self.query = [searchController.searchBar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] ?: @"";
    if (self.query.length) {
        // Nearby first
        self.completer.region = MKCoordinateRegionMakeWithDistance(self.around, 50000, 50000);
        self.completer.queryFragment = self.query;
    } else {
        [self.completer cancel];
        self.results = @[];
    }
    [self.tableView reloadData];
}

- (void)completerDidUpdateResults:(MKLocalSearchCompleter *)completer {
    self.results = self.query.length ? completer.results : @[];
    [self.tableView reloadData];
}

- (void)completer:(MKLocalSearchCompleter *)completer didFailWithError:(NSError *)error {
    self.results = @[];
    [self.tableView reloadData];
}

// Return: the best match for the text, as Maps does
- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    NSString *text = self.query;
    if (!text.length) return;
    MKLocalSearchRequest *request = [[MKLocalSearchRequest alloc] init];
    request.naturalLanguageQuery = text;
    request.region = MKCoordinateRegionMakeWithDistance(self.around, 50000, 50000);
    [self lookUp:request label:text];
}

- (void)lookUp:(MKLocalSearchRequest *)request label:(NSString *)label {
    __weak typeof(self) weakSelf = self;
    [[[MKLocalSearch alloc] initWithRequest:request] startWithCompletionHandler:^(MKLocalSearchResponse *response, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        MKMapItem *item = response.mapItems.firstObject;
        if (!item) {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:RCLocalized(@"No Results")
                message:[NSString stringWithFormat:@"Nothing was found for “%@”.", label] preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"OK") style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
            return;
        }
        [self pickItem:item label:label];
    }];
}

- (void)pickItem:(MKMapItem *)item label:(NSString *)fallback {
    if (self.onPick) self.onPick(item.placemark.coordinate, item.name.length ? item.name : fallback, nil);
}

#pragma mark Table

// Before typing: Current Location, then Your Places and Nearby (when there are any). While typing:
// the places that match.
- (BOOL)typing {
    return self.query.length > 0;
}

- (NSArray<NSString *> *)idleSections {
    NSMutableArray *sections = [NSMutableArray arrayWithObject:@"current"];
    if (self.savedPlaces.count) [sections addObject:@"saved"];
    if (self.nearby.count) [sections addObject:@"nearby"];
    return sections;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return [self typing] ? 1 : [self idleSections].count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if ([self typing]) return self.results.count;
    NSString *kind = [self idleSections][section];
    return [kind isEqualToString:@"current"] ? 1 : [kind isEqualToString:@"saved"] ? self.savedPlaces.count : self.nearby.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if ([self typing]) return self.results.count ? @"Places" : nil;
    NSString *kind = [self idleSections][section];
    return [kind isEqualToString:@"saved"] ? @"Your Places" : [kind isEqualToString:@"nearby"] ? @"Nearby" : nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"Place"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"Place"];
    cell.backgroundColor = [[RCConfigManager sharedManager] tweakColorForKey:@"blockBackground" defaultVal:0.12];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.textLabel.textColor = [UIColor labelColor];
    cell.imageView.image = [UIImage systemImageNamed:@"mappin.circle.fill"];
    cell.imageView.tintColor = [UIColor systemRedColor];
    if ([self typing]) {
        MKLocalSearchCompletion *result = self.results[indexPath.row];
        cell.textLabel.text = result.title;
        cell.detailTextLabel.text = result.subtitle;
        return cell;
    }
    NSString *kind = [self idleSections][indexPath.section];
    if ([kind isEqualToString:@"current"]) {
        cell.textLabel.text = RCLocalized(@"Current Location");
        cell.detailTextLabel.text = nil;
        cell.imageView.image = [UIImage systemImageNamed:@"location.circle.fill"];
        cell.imageView.tintColor = [UIColor systemBlueColor];
    } else if ([kind isEqualToString:@"saved"]) {
        NSDictionary *place = self.savedPlaces[indexPath.row];
        cell.textLabel.text = [place[@"name"] length] ? place[@"name"] : RCLocalized(@"Unnamed Place");
        cell.detailTextLabel.text = RCDistanceText([place[@"radius"] doubleValue]);
        cell.imageView.tintColor = [UIColor systemOrangeColor];
    } else {
        MKMapItem *item = self.nearby[indexPath.row];
        MKPlacemark *mark = item.placemark;
        cell.textLabel.text = item.name;
        cell.detailTextLabel.text = mark.thoroughfare ? [NSString stringWithFormat:RCLocalized(@"%@%@"), mark.subThoroughfare ? [mark.subThoroughfare stringByAppendingString:RCLocalized(@" ")] : @"", mark.thoroughfare] : mark.locality;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if ([self typing]) {
        MKLocalSearchCompletion *completion = self.results[indexPath.row];
        [self lookUp:[[MKLocalSearchRequest alloc] initWithCompletion:completion] label:completion.title];
        return;
    }
    NSString *kind = [self idleSections][indexPath.section];
    if ([kind isEqualToString:@"current"]) {
        if (self.onPickCurrentLocation) self.onPickCurrentLocation();
    } else if ([kind isEqualToString:@"saved"]) {
        NSDictionary *place = self.savedPlaces[indexPath.row];
        if (self.onPick) self.onPick(CLLocationCoordinate2DMake([place[@"latitude"] doubleValue], [place[@"longitude"] doubleValue]),
                                     place[@"address"] ?: place[@"name"], place);
    } else {
        [self pickItem:self.nearby[indexPath.row] label:nil];
    }
}

@end

#pragma mark - The editor

// Laid out like the other trigger screens: a nickname, the event, the place (Search Places, then a
// map whose pin and circle stay at its middle while it moves under them, then the phone's own spot)
// and the distance.
@interface RCLocationTriggerViewController () <MKMapViewDelegate, CLLocationManagerDelegate, UITextFieldDelegate>
@property (nonatomic, copy) NSString *triggerKey;
@property (nonatomic, copy) NSString *placeId;
@property (nonatomic, assign) BOOL arriving;
@property (nonatomic, assign) CLLocationCoordinate2D center;
@property (nonatomic, assign) BOOL hasCenter;
@property (nonatomic, assign) double radius;
// What the user calls the place, if anything; else it goes by its address (or the name of what
// was picked in Search Places)
@property (nonatomic, copy) NSString *nickname;
@property (nonatomic, copy) NSString *address;
// A place just picked keeps its name through the move of the map that shows it
@property (nonatomic, assign) BOOL keepAddress;

@property (nonatomic, strong) CLLocationManager *locationManager;
@property (nonatomic, strong) CLGeocoder *geocoder;
@property (nonatomic, strong) MKMapView *mapView;
@property (nonatomic, strong) UIView *circleView;
@property (nonatomic, strong) UIImageView *pinView;
@property (nonatomic, strong) UITextField *nicknameField;
@property (nonatomic, strong) UIButton *radiusButton;
@property (nonatomic, strong) UISlider *radiusSlider;
@property (nonatomic, assign) BOOL centeredOnUser;
@end

enum { kRCNicknameSection = 0, kRCEventSection, kRCPlaceSection, kRCDistanceSection };
enum { kRCSearchRow = 0, kRCMapRow, kRCCurrentRow };

@implementation RCLocationTriggerViewController

+ (NSString *)nameForArriving:(BOOL)arriving place:(NSString *)place {
    if (!place.length) return arriving ? RCLocalized(@"Arrive at a Place") : RCLocalized(@"Leave a Place");
    return [NSString stringWithFormat:arriving ? @"Arrive at %@" : @"Leave %@", place];
}

- (instancetype)initWithTriggerKey:(NSString *)triggerKey {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _triggerKey = [triggerKey copy];
        _arriving = YES;
        _radius = kRCRadiusDefault;
        if ([triggerKey hasPrefix:kRCArrivePrefix] || [triggerKey hasPrefix:kRCLeavePrefix]) {
            _arriving = [triggerKey hasPrefix:kRCArrivePrefix];
            _placeId = [triggerKey substringFromIndex:(_arriving ? kRCArrivePrefix : kRCLeavePrefix).length];
            [self takePlace:[[RCConfigManager sharedManager] triggerDataForKey:triggerKey][@"place"]];
        }
        if (!_placeId.length) {
            // Eight hex digits: the arrive and leave keys for one place differ only in their prefix
            _placeId = [[[NSUUID UUID].UUIDString stringByReplacingOccurrencesOfString:@"-" withString:@""] substringToIndex:8].lowercaseString;
        }
    }
    return self;
}

- (instancetype)init {
    return [self initWithTriggerKey:nil];
}

// A saved place: its spot, distance, nickname and address
- (void)takePlace:(NSDictionary *)place {
    if (![place isKindOfClass:[NSDictionary class]]) return;
    _center = CLLocationCoordinate2DMake([place[@"latitude"] doubleValue], [place[@"longitude"] doubleValue]);
    _hasCenter = CLLocationCoordinate2DIsValid(_center);
    if ([place[@"radius"] doubleValue] > 0) _radius = RCClampRadius([place[@"radius"] doubleValue]);
    NSString *nickname = [place[@"nickname"] isKindOfClass:[NSString class]] ? place[@"nickname"] : nil;
    NSString *address = [place[@"address"] isKindOfClass:[NSString class]] ? place[@"address"] : nil;
    // Saved before nicknames: its one name counts as the nickname
    if (!nickname && !address && [place[@"name"] isKindOfClass:[NSString class]]) nickname = place[@"name"];
    _nickname = nickname.length ? nickname : nil;
    _address = address.length ? address : nil;
}

- (NSString *)placeName {
    return self.nickname.length ? self.nickname : self.address;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = RCLocalized(@"Location");
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:self.triggerKey ? RCLocalized(@"Save") : RCLocalized(@"Add")
                                                                              style:UIBarButtonItemStyleDone target:self action:@selector(save)];
    self.geocoder = [[CLGeocoder alloc] init];
    self.locationManager = [[CLLocationManager alloc] init];
    self.locationManager.delegate = self;
    [self buildMap];
    [self askForLocation];
    [self showAccessNote];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyTweaks) name:@"RCConfigTweaksChangedNotification" object:nil];
    [self applyTweaks];
}

- (void)applyTweaks {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UIColor *bg = [cm tweakColorForKey:@"mainBackground" defaultVal:0.09];
    self.view.backgroundColor = bg;
    self.tableView.backgroundColor = bg;
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
    [self.tableView reloadData];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) [self applyTweaks];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 4;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == kRCEventSection ? 2 : section == kRCPlaceSection ? 3 : 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"Nickname", @"Trigger Event", @"Place", @"Distance"][section];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == kRCNicknameSection) return @"Leave empty to use the place's address.";
    if (section == kRCPlaceSection) return @"Move the map to put the pin on the place.";
    if (section == kRCDistanceSection) return self.arriving ? @"Runs when the iPhone comes inside the circle."
                                                            : @"Runs when the iPhone goes outside the circle.";
    return nil;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == kRCPlaceSection && indexPath.row == kRCMapRow) return 300;
    return UITableViewAutomaticDimension;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.backgroundColor = [[RCConfigManager sharedManager] tweakColorForKey:@"blockBackground" defaultVal:0.12];

    if (indexPath.section == kRCNicknameSection) {
        // One field across the row, as on Chained Trigger
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UITextField *field = self.nicknameField ?: [[UITextField alloc] init];
        self.nicknameField = field;
        field.text = self.nickname;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
        field.autocapitalizationType = UITextAutocapitalizationTypeWords;
        field.returnKeyType = UIReturnKeyDone;
        field.delegate = self;
        field.translatesAutoresizingMaskIntoConstraints = NO;
        [field removeTarget:self action:@selector(nicknameEdited:) forControlEvents:UIControlEventEditingChanged];
        [field addTarget:self action:@selector(nicknameEdited:) forControlEvents:UIControlEventEditingChanged];
        [self showAddressInField];
        [cell.contentView addSubview:field];
        [NSLayoutConstraint activateConstraints:@[
            [field.leadingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.leadingAnchor],
            [field.trailingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.trailingAnchor],
            [field.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor],
            [field.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor],
            [field.heightAnchor constraintGreaterThanOrEqualToConstant:44],
        ]];
        return cell;
    }

    if (indexPath.section == kRCEventSection) {
        BOOL arriving = indexPath.row == 0;
        cell.textLabel.text = arriving ? RCLocalized(@"Arriving") : RCLocalized(@"Leaving");
        cell.imageView.image = [UIImage systemImageNamed:arriving ? @"location.fill" : @"location.slash.fill"];
        cell.imageView.tintColor = arriving ? [UIColor systemGreenColor] : [UIColor systemOrangeColor];
        cell.accessoryType = arriving == self.arriving ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        return cell;
    }

    if (indexPath.section == kRCPlaceSection && indexPath.row == kRCSearchRow) {
        cell.textLabel.text = RCLocalized(@"Search Places");
        cell.imageView.image = [UIImage systemImageNamed:@"magnifyingglass"];
        cell.imageView.tintColor = [UIColor secondaryLabelColor];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }

    if (indexPath.section == kRCPlaceSection && indexPath.row == kRCMapRow) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        MKMapView *map = self.mapView;
        [map removeFromSuperview];
        [cell.contentView addSubview:map];
        [NSLayoutConstraint activateConstraints:@[
            [map.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor],
            [map.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor],
            [map.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor],
            [map.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor],
        ]];
        return cell;
    }

    if (indexPath.section == kRCPlaceSection) {
        cell.textLabel.text = RCLocalized(@"Use Current Location");
        cell.textLabel.textColor = [UIColor systemBlueColor];
        cell.imageView.image = [UIImage systemImageNamed:@"location.circle"];
        return cell;
    }

    // Distance: the slider between a small and a large circle, then its value
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UIImageView *small = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"circle"]];
    small.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:10];
    UIImageView *large = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"circle"]];
    large.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:19];
    for (UIImageView *view in @[small, large]) {
        view.tintColor = [UIColor secondaryLabelColor];
        [view setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    }
    UISlider *slider = [[UISlider alloc] init];
    // On a log scale, so a short distance moves in small steps and a long one in large ones
    slider.minimumValue = log10(kRCRadiusMin);
    slider.maximumValue = log10(kRCSliderMax);
    slider.value = log10(MIN(self.radius, kRCSliderMax));
    [slider addTarget:self action:@selector(radiusChanged:) forControlEvents:UIControlEventValueChanged];
    [slider addTarget:self action:@selector(radiusSettled) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    self.radiusSlider = slider;
    // The value: tap it to type any distance
    UIButton *value = [UIButton buttonWithType:UIButtonTypeSystem];
    value.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:17 weight:UIFontWeightSemibold];
    value.contentHorizontalAlignment = UIControlContentHorizontalAlignmentRight;
    value.accessibilityHint = @"Type a distance";
    [value addTarget:self action:@selector(typeDistance) forControlEvents:UIControlEventTouchUpInside];
    self.radiusButton = value;
    [self showRadius];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[small, slider, large, value]];
    row.spacing = 10;
    row.alignment = UIStackViewAlignmentCenter;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:row];
    UILayoutGuide *margins = cell.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [row.leadingAnchor constraintEqualToAnchor:margins.leadingAnchor],
        [row.trailingAnchor constraintEqualToAnchor:margins.trailingAnchor],
        [row.topAnchor constraintEqualToAnchor:margins.topAnchor],
        [row.bottomAnchor constraintEqualToAnchor:margins.bottomAnchor],
        [value.widthAnchor constraintEqualToConstant:76],
    ]];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == kRCEventSection) {
        self.arriving = indexPath.row == 0;
        for (NSInteger row = 0; row < 2; row++) {
            [tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:row inSection:kRCEventSection]].accessoryType =
                (row == 0) == self.arriving ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        }
        // The distance footer follows the event
        UITableViewHeaderFooterView *footer = [tableView footerViewForSection:kRCDistanceSection];
        footer.textLabel.text = [self tableView:tableView titleForFooterInSection:kRCDistanceSection];
        [footer setNeedsLayout];
    } else if (indexPath.section == kRCPlaceSection && indexPath.row == kRCSearchRow) {
        [self openSearch];
    } else if (indexPath.section == kRCPlaceSection && indexPath.row == kRCCurrentRow) {
        [self useCurrentLocation];
    }
}

#pragma mark - Search Places

- (void)openSearch {
    [self.nicknameField resignFirstResponder];
    RCPlaceSearchViewController *search = [[RCPlaceSearchViewController alloc] init];
    search.around = self.mapView.userLocation.location ? self.mapView.userLocation.coordinate : self.mapView.centerCoordinate;
    __weak typeof(self) weakSelf = self;
    search.onPick = ^(CLLocationCoordinate2D coordinate, NSString *label, NSDictionary *saved) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (saved) {
            // Another trigger's place: the same nickname and distance too (the distance row shows it)
            NSString *nickname = self.nickname;
            [self takePlace:saved];
            if (!self.nickname.length) self.nickname = nickname;
        } else {
            self.address = label;
        }
        self.keepAddress = YES;
        [self.navigationController popToViewController:self animated:YES];
        [self.tableView reloadData];
        [self showCenter:coordinate animated:YES];
    };
    search.onPickCurrentLocation = ^{
        __strong typeof(weakSelf) self = weakSelf;
        [self.navigationController popToViewController:self animated:YES];
        [self useCurrentLocation];
    };
    [self.navigationController pushViewController:search animated:YES];
}

#pragma mark - Map

- (void)buildMap {
    MKMapView *map = [[MKMapView alloc] init];
    map.delegate = self;
    map.pitchEnabled = NO;
    map.rotateEnabled = NO;
    map.translatesAutoresizingMaskIntoConstraints = NO;
    CLAuthorizationStatus status = [self authorization];
    map.showsUserLocation = status == kCLAuthorizationStatusAuthorizedAlways || status == kCLAuthorizationStatusAuthorizedWhenInUse;
    self.mapView = map;

    UIView *circle = [[UIView alloc] init];
    circle.userInteractionEnabled = NO;
    circle.backgroundColor = [[UIColor systemBlueColor] colorWithAlphaComponent:0.16];
    circle.layer.borderColor = [[UIColor systemBlueColor] colorWithAlphaComponent:0.75].CGColor;
    circle.layer.borderWidth = 2;
    [map addSubview:circle];
    self.circleView = circle;
    UIImageView *pin = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"mappin"]];
    pin.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:30 weight:UIImageSymbolWeightSemibold];
    pin.tintColor = [UIColor systemRedColor];
    pin.userInteractionEnabled = NO;
    [pin sizeToFit];
    [map addSubview:pin];
    self.pinView = pin;

    // Zoom in and out by steps, around the pin
    UIVisualEffectView *zoom = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterial]];
    zoom.translatesAutoresizingMaskIntoConstraints = NO;
    zoom.layer.cornerRadius = 10;
    zoom.layer.cornerCurve = kCACornerCurveContinuous;
    zoom.clipsToBounds = YES;
    UIStackView *buttons = [[UIStackView alloc] init];
    buttons.axis = UILayoutConstraintAxisVertical;
    buttons.translatesAutoresizingMaskIntoConstraints = NO;
    for (NSString *symbol in @[@"plus", @"minus"]) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        [button setImage:[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
        button.tintColor = [UIColor labelColor];
        button.accessibilityLabel = [symbol isEqualToString:@"plus"] ? @"Zoom In" : @"Zoom Out";
        [button addTarget:self action:[symbol isEqualToString:@"plus"] ? @selector(zoomIn) : @selector(zoomOut) forControlEvents:UIControlEventTouchUpInside];
        [button.widthAnchor constraintEqualToConstant:40].active = YES;
        [button.heightAnchor constraintEqualToConstant:40].active = YES;
        [buttons addArrangedSubview:button];
        if ([symbol isEqualToString:@"plus"]) {
            UIView *line = [[UIView alloc] init];
            line.backgroundColor = [UIColor separatorColor];
            [line.heightAnchor constraintEqualToConstant:1.0 / UIScreen.mainScreen.scale].active = YES;
            [buttons addArrangedSubview:line];
        }
    }
    [zoom.contentView addSubview:buttons];
    [map addSubview:zoom];
    [NSLayoutConstraint activateConstraints:@[
        [buttons.topAnchor constraintEqualToAnchor:zoom.contentView.topAnchor],
        [buttons.bottomAnchor constraintEqualToAnchor:zoom.contentView.bottomAnchor],
        [buttons.leadingAnchor constraintEqualToAnchor:zoom.contentView.leadingAnchor],
        [buttons.trailingAnchor constraintEqualToAnchor:zoom.contentView.trailingAnchor],
        [zoom.trailingAnchor constraintEqualToAnchor:map.trailingAnchor constant:-10],
        [zoom.bottomAnchor constraintEqualToAnchor:map.bottomAnchor constant:-26], // clear of the Legal link
    ]];

    if (self.hasCenter) {
        self.keepAddress = self.address.length > 0;
        [self showCenter:self.center animated:NO];
    }
}

- (void)zoomIn {
    [self zoomBy:0.5];
}

- (void)zoomOut {
    [self zoomBy:2.0];
}

- (void)zoomBy:(double)factor {
    MKCoordinateRegion region = self.mapView.region;
    region.span.latitudeDelta = MIN(170, MAX(0.0005, region.span.latitudeDelta * factor));
    region.span.longitudeDelta = MIN(350, MAX(0.0005, region.span.longitudeDelta * factor));
    self.keepAddress = YES; // the pin stays put: the same place
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self.mapView setRegion:region animated:YES];
}

// Zoomed so the circle shows with room around it
- (void)showCenter:(CLLocationCoordinate2D)center animated:(BOOL)animated {
    double span = MAX(self.radius * 3.4, 450);
    [self.mapView setRegion:MKCoordinateRegionMakeWithDistance(center, span, span) animated:animated];
}

- (void)layoutCircle {
    MKMapView *map = self.mapView;
    if (!map || map.bounds.size.width <= 0) return;
    CGPoint middle = CGPointMake(CGRectGetMidX(map.bounds), CGRectGetMidY(map.bounds));
    CLLocationCoordinate2D center = map.centerCoordinate;
    // A point the radius east of the middle, on screen, is how big the circle is
    double metersPerDegree = 111320.0 * cos(center.latitude * M_PI / 180.0);
    if (metersPerDegree <= 0) return;
    CLLocationCoordinate2D edge = CLLocationCoordinate2DMake(center.latitude, center.longitude + self.radius / metersPerDegree);
    CGFloat points = fabs([map convertCoordinate:edge toPointToView:map].x - middle.x);
    [UIView performWithoutAnimation:^{
        self.circleView.bounds = CGRectMake(0, 0, points * 2, points * 2);
        self.circleView.center = middle;
        self.circleView.layer.cornerRadius = points;
        // The pin's point on the middle
        self.pinView.center = CGPointMake(middle.x, middle.y - self.pinView.bounds.size.height / 2 + 3);
    }];
    [map bringSubviewToFront:self.circleView];
    [map bringSubviewToFront:self.pinView];
}

- (void)mapViewDidChangeVisibleRegion:(MKMapView *)mapView {
    [self layoutCircle];
}

- (void)mapView:(MKMapView *)mapView regionDidChangeAnimated:(BOOL)animated {
    [self layoutCircle];
    self.center = mapView.centerCoordinate;
    self.hasCenter = YES;
    // A place just picked keeps its name; a move of the user's own goes by the new address
    if (self.keepAddress) { self.keepAddress = NO; return; }
    [self addressFromMap];
}

- (void)mapView:(MKMapView *)mapView didUpdateUserLocation:(MKUserLocation *)userLocation {
    // A new place starts where the phone is
    if (self.centeredOnUser || self.triggerKey || self.hasCenter || !userLocation.location) return;
    self.centeredOnUser = YES;
    [self showCenter:userLocation.coordinate animated:NO];
}

- (void)useCurrentLocation {
    CLLocation *location = self.mapView.userLocation.location;
    if (!location) {
        [self askForLocation];
        return;
    }
    [self showCenter:location.coordinate animated:YES];
}

// The address under the pin
- (void)addressFromMap {
    CLLocation *location = [[CLLocation alloc] initWithLatitude:self.center.latitude longitude:self.center.longitude];
    [self.geocoder cancelGeocode];
    __weak typeof(self) weakSelf = self;
    [self.geocoder reverseGeocodeLocation:location completionHandler:^(NSArray<CLPlacemark *> *placemarks, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        CLPlacemark *mark = placemarks.firstObject;
        NSString *address = mark.name ?: mark.thoroughfare ?: mark.locality;
        if (!self || !address.length) return;
        self.address = address;
        [self showAddressInField];
    }];
}

#pragma mark - Nickname and distance

// The address shows in the empty Nickname field: what the trigger is called without one
- (void)showAddressInField {
    self.nicknameField.placeholder = self.address.length ? self.address : RCLocalized(@"Nickname");
}

- (void)nicknameEdited:(UITextField *)field {
    NSString *nickname = [field.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    self.nickname = nickname.length ? nickname : nil;
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)radiusChanged:(UISlider *)slider {
    double meters = pow(10, slider.value);
    // Two figures: 120 m, 1,500 m, 24 km
    double step = pow(10, floor(log10(meters)) - 1);
    meters = RCClampRadius(round(meters / step) * step);
    if (meters == self.radius) return;
    self.radius = meters;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self showRadius];
    [self layoutCircle];
}

// Let go: zoomed out (or in) so the whole circle shows, when it no longer fits or is lost in the map
- (void)radiusSettled {
    MKMapView *map = self.mapView;
    double shown = MKMetersBetweenMapPoints(MKMapPointMake(MKMapRectGetMinX(map.visibleMapRect), MKMapRectGetMidY(map.visibleMapRect)),
                                            MKMapPointMake(MKMapRectGetMaxX(map.visibleMapRect), MKMapRectGetMidY(map.visibleMapRect)));
    if (self.radius * 2 > shown * 0.9 || self.radius * 2 < shown * 0.15) {
        self.keepAddress = YES;
        [self showCenter:map.centerCoordinate animated:YES];
    }
}

- (void)showRadius {
    [UIView performWithoutAnimation:^{
        [self.radiusButton setTitle:RCDistanceText(self.radius) forState:UIControlStateNormal];
        [self.radiusButton layoutIfNeeded];
    }];
}

- (void)typeDistance {
    BOOL miles = RCUsesMiles();
    double perUnit = miles ? 1609.344 : 1000.0;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:RCLocalized(@"Distance")
        message:[NSString stringWithFormat:@"In %@, from %@ to %@.", miles ? @"miles" : @"kilometres", RCDistanceText(kRCRadiusMin), RCDistanceText(RCRadiusMax())]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.keyboardType = UIKeyboardTypeDecimalPad;
        NSNumberFormatter *number = [[NSNumberFormatter alloc] init];
        number.maximumFractionDigits = 2;
        field.text = [number stringFromNumber:@(self.radius / perUnit)];
        field.placeholder = miles ? RCLocalized(@"Miles") : RCLocalized(@"Kilometres");
    }];
    [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Done") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSNumberFormatter *number = [[NSNumberFormatter alloc] init];
        NSNumber *typed = [number numberFromString:weakAlert.textFields.firstObject.text ?: @""];
        if (!typed || typed.doubleValue <= 0) return;
        self.radius = RCClampRadius(typed.doubleValue * perUnit);
        self.radiusSlider.value = log10(MIN(self.radius, kRCSliderMax));
        [self showRadius];
        self.keepAddress = YES;
        [self showCenter:self.mapView.centerCoordinate animated:YES];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - Permission

- (CLAuthorizationStatus)authorization {
    return self.locationManager.authorizationStatus; // the app runs on iOS 14 and later
}

// While in use first (for the map), then Always (for the trigger), as iOS asks for them in turn
- (void)askForLocation {
    CLAuthorizationStatus status = [self authorization];
    if (status == kCLAuthorizationStatusNotDetermined) [self.locationManager requestWhenInUseAuthorization];
    else if (status == kCLAuthorizationStatusAuthorizedWhenInUse) [self.locationManager requestAlwaysAuthorization];
}

- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager {
    CLAuthorizationStatus status = [self authorization];
    if (status == kCLAuthorizationStatusAuthorizedWhenInUse) [self.locationManager requestAlwaysAuthorization];
    self.mapView.showsUserLocation = status == kCLAuthorizationStatusAuthorizedAlways || status == kCLAuthorizationStatusAuthorizedWhenInUse;
    [self showAccessNote];
}

- (void)openLocationSettings {
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:UIApplicationOpenSettingsURLString] options:@{} completionHandler:nil];
}

// At the top while Location access isn't Always (and iOS isn't about to ask): the trigger can't run
// in the background until it is. Off again as soon as it changes, back from Settings too.
- (void)showAccessNote {
    CLAuthorizationStatus status = [self authorization];
    if (status == kCLAuthorizationStatusAuthorizedAlways || status == kCLAuthorizationStatusNotDetermined) {
        self.tableView.tableHeaderView = nil;
        return;
    }
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UIView *header = [[UIView alloc] init];
    UIView *box = [[UIView alloc] init];
    box.translatesAutoresizingMaskIntoConstraints = NO;
    box.backgroundColor = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
    box.layer.cornerRadius = 10;
    [header addSubview:box];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"location.slash.fill"]];
    icon.tintColor = [UIColor systemOrangeColor];
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    [icon setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UILabel *label = [[UILabel alloc] init];
    label.text = RCLocalized(@"Arriving and leaving work in the background only when RemoteCompanion's Location access is set to Always.");
    label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = [UIColor secondaryLabelColor];
    label.numberOfLines = 0;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:RCLocalized(@"Open Settings") forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [button addTarget:self action:@selector(openLocationSettings) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *view in @[icon, label, button]) [box addSubview:view];
    [NSLayoutConstraint activateConstraints:@[
        [box.topAnchor constraintEqualToAnchor:header.topAnchor constant:12],
        [box.bottomAnchor constraintEqualToAnchor:header.bottomAnchor],
        [box.leadingAnchor constraintEqualToAnchor:header.layoutMarginsGuide.leadingAnchor],
        [box.trailingAnchor constraintEqualToAnchor:header.layoutMarginsGuide.trailingAnchor],
        [icon.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14],
        [icon.topAnchor constraintEqualToAnchor:box.topAnchor constant:13],
        [icon.widthAnchor constraintEqualToConstant:20],
        [label.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:12],
        [label.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-14],
        [label.topAnchor constraintEqualToAnchor:box.topAnchor constant:12],
        [button.leadingAnchor constraintEqualToAnchor:label.leadingAnchor],
        [button.topAnchor constraintEqualToAnchor:label.bottomAnchor constant:4],
        [button.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-6],
    ]];
    self.tableView.tableHeaderView = header;
    [self sizeAccessNote];
}

// A table header keeps the frame it's given: its height from the text at the table's width
- (void)sizeAccessNote {
    UIView *header = self.tableView.tableHeaderView;
    CGFloat width = self.tableView.bounds.size.width;
    if (!header || width <= 0) return;
    header.layoutMargins = UIEdgeInsetsMake(0, self.tableView.layoutMargins.left, 0, self.tableView.layoutMargins.right);
    CGSize size = [header systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height)
                        withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    if (fabs(header.frame.size.height - size.height) < 0.5 && fabs(header.frame.size.width - width) < 0.5) return;
    header.frame = CGRectMake(0, 0, width, size.height);
    self.tableView.tableHeaderView = header;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self sizeAccessNote];
}

#pragma mark - Save

- (void)save {
    [self.nicknameField resignFirstResponder];
    if (!self.hasCenter) return;
    if ([self authorization] != kCLAuthorizationStatusAuthorizedAlways) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:RCLocalized(@"Location Access")
            message:RCLocalized(@"Arriving and leaving work in the background only when RemoteCompanion's Location access is set to Always.")
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Open Settings") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [[UIApplication sharedApplication] openURL:[NSURL URLWithString:UIApplicationOpenSettingsURLString] options:@{} completionHandler:nil];
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Save Anyway") style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) { [self saveConfirmed]; }]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    [self saveConfirmed];
}

- (void)saveConfirmed {
    RCConfigManager *config = [RCConfigManager sharedManager];
    NSString *key = [(self.arriving ? kRCArrivePrefix : kRCLeavePrefix) stringByAppendingString:self.placeId];
    NSString *name = [RCLocationTriggerViewController nameForArriving:self.arriving place:[self placeName]];
    // name: what the place goes by (the nickname, else the address), for the trigger's name and
    // SpringBoard; nickname and address each kept, for editing
    NSDictionary *place = @{ @"name": [self placeName] ?: @"", @"nickname": self.nickname ?: @"", @"address": self.address ?: @"",
                             @"latitude": @(self.center.latitude), @"longitude": @(self.center.longitude), @"radius": @(self.radius) };

    if (self.triggerKey) {
        NSMutableDictionary *data = [[config triggerDataForKey:self.triggerKey] mutableCopy] ?: [NSMutableDictionary dictionary];
        data[@"name"] = name;
        data[@"place"] = place;
        if (!data[@"actions"]) data[@"actions"] = @[];
        if (!data[@"enabled"]) data[@"enabled"] = @YES;
        [config updateTrigger:key withData:data];
        if (![key isEqualToString:self.triggerKey]) [config removeTrigger:self.triggerKey];
        // The actions screen below moves to the new key
        NSArray *vcs = self.navigationController.viewControllers;
        NSUInteger index = [vcs indexOfObject:self];
        if (index != NSNotFound && index > 0 && [vcs[index - 1] isKindOfClass:[RCActionsViewController class]]) {
            RCActionsViewController *actionsVC = vcs[index - 1];
            [actionsVC setValue:key forKey:@"triggerKey"];
            actionsVC.title = name;
        }
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }

    [config updateTrigger:key withData:@{ @"name": name, @"enabled": @YES, @"actions": @[], @"place": place }];
    RCActionsViewController *vc = [[RCActionsViewController alloc] initWithTriggerKey:key];
    NSMutableArray *vcs = [self.navigationController.viewControllers mutableCopy];
    [vcs removeLastObject];
    [vcs addObject:vc];
    [self.navigationController setViewControllers:vcs animated:YES];
}

@end
