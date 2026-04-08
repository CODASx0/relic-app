#import <UIKit/UIKit.h>

typedef enum {
    BubbleSideLeft,
    BubbleSideRight
} BubbleSide;

@interface BubbleView : UIView

+ (BubbleView *)bubbleWithSender:(NSString *)sender
                            time:(NSString *)time
                            text:(NSString *)text
                            side:(BubbleSide)side
                           color:(UIColor *)color
                        maxWidth:(CGFloat)maxWidth;

+ (CGFloat)heightForText:(NSString *)text sender:(NSString *)sender maxWidth:(CGFloat)maxWidth;

- (void)configureWithSender:(NSString *)sender
                       time:(NSString *)time
                       text:(NSString *)text
                       side:(BubbleSide)side
                      color:(UIColor *)color
                   maxWidth:(CGFloat)maxWidth;

- (CGFloat)totalHeight;

@end
