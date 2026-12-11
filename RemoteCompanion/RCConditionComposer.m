#import "RCConditionComposer.h"
#import "RCStrings.h"
#import "RCConditionPickerViewController.h"
#import "RCAppPickerViewController.h"
#import "RCNumberSettingViewController.h"
#import "RCTimeRangeViewController.h"
#import "RCVariableConditionViewController.h"
#import "RCConfigManager.h"

@implementation RCConditionComposer

+ (void)presentFrom:(UIViewController *)presenter
                 in:(UINavigationController *)navigationController
        definitions:(NSArray<NSDictionary *> *)definitions
              title:(NSString *)title
           existing:(NSDictionary *)existing
       otherActions:(NSArray *)otherActions
        allowsRound:(BOOL)allowsRound
           onPicked:(void (^)(NSDictionary *))onPicked {
    UINavigationController *nav = navigationController ?: presenter.navigationController;
    if (!presenter || !nav || !onPicked) return;

    NSArray *conditions = definitions ?: @[];
    if (![RCConfigManager supportsFocus]) {
        conditions = [conditions filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"key != 'focus'"]];
    }

    UIViewController *picker = [RCConditionPickerViewController pickerWithConditions:conditions title:title existing:existing
        onValueSelected:^(NSDictionary *condition, NSDictionary *value) {
            onPicked(@{
                @"conditionKey": condition[@"key"] ?: @"",
                @"conditionTitle": condition[@"title"] ?: @"Condition",
                @"expectedValue": value[@"value"] ?: @"",
                @"expectedTitle": value[@"title"] ?: @"Value"
            });
        }
        onInputRequested:^(NSDictionary *condition) {
            [self presentInputForCondition:condition
                                  existing:existing
                              otherActions:otherActions
                               allowsRound:allowsRound
                                 presenter:presenter
                                       nav:nav
                                  onPicked:onPicked];
        }];
    [nav pushViewController:picker animated:YES];
}

#pragma mark - Values

+ (void)presentInputForCondition:(NSDictionary *)condition
                        existing:(NSDictionary *)existing
                    otherActions:(NSArray *)otherActions
                     allowsRound:(BOOL)allowsRound
                       presenter:(UIViewController *)presenter
                             nav:(UINavigationController *)nav
                        onPicked:(void (^)(NSDictionary *))onPicked {
    NSString *key = [condition[@"key"] description] ?: @"";
    NSString *conditionTitle = [condition[@"title"] description] ?: @"Condition";

    // Text: a name to match (Wi-Fi network, Bluetooth device), case-insensitive
    if ([condition[@"input"] isEqualToString:@"text"]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:conditionTitle
                                                                       message:condition[@"inputMessage"] ?: @"Matches the exact name (case doesn't matter)."
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
            textField.placeholder = condition[@"placeholder"];
            textField.autocorrectionType = UITextAutocorrectionTypeNo;
            textField.text = [existing[@"expectedValue"] description];
        }];
        [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Save") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            NSString *name = [alert.textFields[0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (name.length == 0) return;
            onPicked(@{ @"conditionKey": key, @"conditionTitle": conditionTitle,
                        @"expectedValue": name, @"expectedTitle": name });
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
        [self configurePopoverForAlert:alert presenter:presenter];
        [presenter presentViewController:alert animated:YES completion:nil];
        return;
    }

    // Variable: how to compare, then the name (and the value to compare with)
    if ([condition[@"input"] isEqualToString:@"variable"]) {
        NSDictionary *old = [[existing[@"conditionKey"] description] isEqualToString:@"variable"] ? existing : nil;
        RCVariableConditionViewController *editor = [[RCVariableConditionViewController alloc] initWithCondition:old otherActions:otherActions];
        editor.onSave = ^(NSString *name, NSString *comparison, NSString *value) {
            NSString *comparisonTitle = [RCVariableConditionViewController titleForComparison:comparison].lowercaseString;
            NSString *phrase = value.length ? [NSString stringWithFormat:@"%@ %@", comparisonTitle, value] : comparisonTitle;
            onPicked(@{ @"conditionKey": @"variable", @"conditionTitle": name,
                        @"variable": name, @"comparison": comparison, @"expectedValue": value, @"expectedTitle": phrase });
        };
        [self presentSheet:[[UINavigationController alloc] initWithRootViewController:editor] from:nav after:0.35];
        return;
    }

    // Threshold: above / below a percentage (battery, volume)
    if ([condition[@"input"] isEqualToString:@"threshold"]) {
        NSString *current = nil;
        NSInteger choice = 0;
        if ([[existing[@"conditionKey"] description] isEqualToString:key]) {
            NSString *raw = [[existing[@"expectedValue"] description] uppercaseString];
            if ([raw hasPrefix:@"BELOW "]) choice = 1;
            NSRange space = [raw rangeOfString:@" "];
            if (space.location != NSNotFound) current = [[existing[@"expectedValue"] description] substringFromIndex:space.location + 1];
        }
        RCNumberSettingViewController *editor = [[RCNumberSettingViewController alloc] initWithTitle:conditionTitle label:RCLocalized(@"Percent") value:current otherActions:otherActions];
        editor.choices = @[@"Above", @"Below"];
        editor.selectedChoice = choice;
        editor.placeholder = RCLocalized(@"50");
        editor.maximum = 100;
        editor.note = @"True when the level is above or below this percentage.";
        editor.allowsRound = allowsRound;
        editor.onSave = ^(id typed, NSInteger picked) {
            NSString *word = picked == 1 ? @"Below" : @"Above";
            NSString *value = [typed description];
            onPicked(@{
                @"conditionKey": key,
                @"conditionTitle": conditionTitle,
                @"expectedValue": [NSString stringWithFormat:@"%@ %@", word.uppercaseString, value],
                @"expectedTitle": [NSString stringWithFormat:@"%@ %@%%", word.lowercaseString, value]
            });
        };
        [self presentSheet:[[UINavigationController alloc] initWithRootViewController:editor] from:nav after:0.35];
        return;
    }

    if ([key isEqualToString:@"time_between"]) {
        NSString *current = [existing[@"conditionKey"] isEqualToString:@"time_between"] ? [existing[@"expectedValue"] description] : nil;
        RCTimeRangeViewController *editor = [[RCTimeRangeViewController alloc] initWithRange:current];
        editor.onSave = ^(NSString *value, NSString *rangeTitle) {
            onPicked(@{ @"conditionKey": @"time_between", @"conditionTitle": @"Time of Day",
                        @"expectedValue": value, @"expectedTitle": rangeTitle });
        };
        [self presentSheet:[[UINavigationController alloc] initWithRootViewController:editor] from:nav after:0.35];
        return;
    }

    if ([key isEqualToString:@"front_app"]) {
        // Any of several apps: expectedValues holds them all, expectedValue the first (older builds)
        RCAppPickerViewController *appPicker = [[RCAppPickerViewController alloc] init];
        appPicker.allowsMultipleApps = YES;
        if ([[existing[@"conditionKey"] description] isEqualToString:@"front_app"]) {
            NSArray *oldIds = [existing[@"expectedValues"] isKindOfClass:[NSArray class]] ? existing[@"expectedValues"]
                : ([existing[@"expectedValue"] isKindOfClass:[NSString class]] ? @[existing[@"expectedValue"]] : nil);
            appPicker.selectedBundleIds = oldIds;
        }
        appPicker.suppressAutoPop = YES;
        appPicker.onAppsSelected = ^(NSArray<NSString *> *names, NSArray<NSString *> *bundleIds) {
            if (bundleIds.count == 0) return;
            NSMutableDictionary *picked = [@{
                @"conditionKey": @"front_app",
                @"conditionTitle": @"Front Application",
                @"expectedValue": bundleIds.firstObject,
                @"expectedTitle": [names componentsJoinedByString:@", "]
            } mutableCopy];
            if (bundleIds.count > 1) picked[@"expectedValues"] = bundleIds;
            [nav popToViewController:presenter animated:YES];
            onPicked(picked);
        };
        [nav pushViewController:appPicker animated:YES];
        return;
    }

    NSArray *values = condition[@"values"] ?: @[];
    UIAlertController *picker = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:RCLocalized(@"%@ is..."), conditionTitle]
                                                                     message:nil
                                                              preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSDictionary *value in values) {
        [picker addAction:[UIAlertAction actionWithTitle:value[@"title"] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            onPicked(@{
                @"conditionKey": key,
                @"conditionTitle": conditionTitle,
                @"expectedValue": value[@"value"] ?: @"",
                @"expectedTitle": value[@"title"] ?: @"Value"
            });
        }]];
    }
    [picker addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self configurePopoverForAlert:picker presenter:presenter];
    [presenter presentViewController:picker animated:YES completion:nil];
}

#pragma mark - Presentation

+ (void)presentSheet:(UIViewController *)editor from:(UIViewController *)host after:(NSTimeInterval)delay {
    if (@available(iOS 15.0, *)) {
        if ([editor isKindOfClass:[UINavigationController class]]) {
            UISheetPresentationController *sheet = ((UINavigationController *)editor).sheetPresentationController;
            sheet.detents = @[[UISheetPresentationControllerDetent mediumDetent], [UISheetPresentationControllerDetent largeDetent]];
            sheet.prefersGrabberVisible = YES;
        }
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *top = host.presentedViewController ?: host;
        while (top.presentedViewController) top = top.presentedViewController;
        [top presentViewController:editor animated:YES completion:nil];
    });
}

+ (void)configurePopoverForAlert:(UIAlertController *)alert presenter:(UIViewController *)presenter {
    if (!alert.popoverPresentationController) return;
    alert.popoverPresentationController.sourceView = presenter.view;
    alert.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(presenter.view.bounds), CGRectGetMidY(presenter.view.bounds), 1, 1);
}

@end
