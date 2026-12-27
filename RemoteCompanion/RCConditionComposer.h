#import <UIKit/UIKit.h>

// The condition list and its value screens, shared by the If / Else If editor and Settings > Rules.
// Picks a condition, then its value, and hands back an If-style dictionary:
// conditionKey, conditionTitle, expectedValue, expectedTitle, and expectedValues for several apps.
@interface RCConditionComposer : NSObject

// presenter: where alerts and sheets come from. navigationController: where the list and input
// screens are pushed. otherActions: the trigger's actions, for the variables they set.
+ (void)presentFrom:(UIViewController *)presenter
                 in:(UINavigationController *)navigationController
        definitions:(NSArray<NSDictionary *> *)definitions
              title:(NSString *)title
           existing:(NSDictionary *)existing
       otherActions:(NSArray *)otherActions
        allowsRound:(BOOL)allowsRound
           onPicked:(void (^)(NSDictionary *condition))onPicked;

@end
