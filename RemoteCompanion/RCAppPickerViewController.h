#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// The Front Application condition's value for any app (not the Home Screen)
extern NSString *const RCAnyAppIdentifier;

// Lists the installed apps. Any other bundle ID, such as a hidden system app's, can be typed in the search field.
@interface RCAppPickerViewController : UITableViewController

@property (nonatomic, copy) void (^onAppSelected)(NSString *name, NSString *bundleId);
@property (nonatomic, assign) BOOL suppressAutoPop;

// Several apps can be ticked; Done hands them over, in the order they were ticked.
// selectedBundleIds are ticked to begin with.
@property (nonatomic, assign) BOOL allowsMultipleApps;
// Exclusion lists may be empty; action pickers still require at least one app.
@property (nonatomic, assign) BOOL allowsEmptySelection;
@property (nonatomic, copy, nullable) NSArray<NSString *> *selectedBundleIds;
// Any App above the list, for a condition: picking it hands over RCAnyAppIdentifier alone
@property (nonatomic, assign) BOOL allowsAnyApp;
@property (nonatomic, copy, nullable) void (^onAppsSelected)(NSArray<NSString *> *names, NSArray<NSString *> *bundleIds);

// The installed apps' names, joined by commas; one that is no longer installed keeps its id
NSString *RCAppNamesForBundleIds(NSArray<NSString *> *bundleIds);

@end

NS_ASSUME_NONNULL_END
