#import "BubbleView.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kBubbleRadius  = 16.0;
static const CGFloat kPadH          = 12.0;
static const CGFloat kPadV          = 8.0;
static const CGFloat kMinBubbleH    = 30.0;
static const CGFloat kHeaderGap     = 3.0;
static const CGFloat kNameFontSize  = 11.0;
static const CGFloat kTextFontSize  = 13.0;

#pragma mark - BubbleView

@implementation BubbleView {
    CGFloat _totalHeight;
}

+ (CGFloat)heightForText:(NSString *)text sender:(NSString *)sender maxWidth:(CGFloat)maxWidth
{
    UIFont *nameFont = [UIFont systemFontOfSize:kNameFontSize];
    UIFont *textFont = [UIFont systemFontOfSize:kTextFontSize];

    CGFloat textMaxW = maxWidth * 0.9 - kPadH * 2;
    CGSize textSize = [text sizeWithFont:textFont
                       constrainedToSize:CGSizeMake(textMaxW, CGFLOAT_MAX)
                           lineBreakMode:NSLineBreakByWordWrapping];

    CGFloat bubbleH = MAX(textSize.height + kPadV * 2, kMinBubbleH);
    CGFloat headerH = [@"X" sizeWithFont:nameFont].height;
    return headerH + kHeaderGap + bubbleH + 4;
}

+ (BubbleView *)bubbleWithSender:(NSString *)sender
                            time:(NSString *)time
                            text:(NSString *)text
                            side:(BubbleSide)side
                           color:(UIColor *)color
                        maxWidth:(CGFloat)maxWidth
{
    BubbleView *v = [[BubbleView alloc] init];
    if (v) {
        v.backgroundColor = [UIColor clearColor];
        [v buildWithSender:sender time:time text:text side:side color:color maxWidth:maxWidth];
    }
    return v;
}

- (void)buildWithSender:(NSString *)sender
                   time:(NSString *)time
                   text:(NSString *)text
                   side:(BubbleSide)side
                  color:(UIColor *)color
               maxWidth:(CGFloat)maxWidth
{
    UIFont *nameFont = [UIFont systemFontOfSize:kNameFontSize];
    UIFont *textFont = [UIFont systemFontOfSize:kTextFontSize];

    UIColor *nameColor = [UIColor colorWithRed:0.40 green:0.40 blue:0.40 alpha:1.0];
    UIColor *timeColor = [UIColor colorWithRed:0.62 green:0.62 blue:0.62 alpha:1.0];

    UIColor *bubbleColor = color;

    CGFloat textMaxW = maxWidth * 0.9 - kPadH * 2;

    CGSize textSize = [text sizeWithFont:textFont
                       constrainedToSize:CGSizeMake(textMaxW, CGFLOAT_MAX)
                           lineBreakMode:NSLineBreakByWordWrapping];

    CGFloat bubbleW = textSize.width + kPadH * 2;
    CGFloat bubbleH = MAX(textSize.height + kPadV * 2, kMinBubbleH);

    // Header
    NSString *header = [NSString stringWithFormat:@"%@  %@", sender, time];
    UILabel *headerLabel = [[UILabel alloc] init];
    headerLabel.backgroundColor = [UIColor clearColor];

    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] initWithString:header];
    [attr addAttribute:NSFontAttributeName value:nameFont range:NSMakeRange(0, [sender length])];
    [attr addAttribute:NSForegroundColorAttributeName value:nameColor range:NSMakeRange(0, [sender length])];
    NSRange timeRange = NSMakeRange([sender length] + 2, [time length]);
    [attr addAttribute:NSFontAttributeName value:nameFont range:timeRange];
    [attr addAttribute:NSForegroundColorAttributeName value:timeColor range:timeRange];
    headerLabel.attributedText = attr;
    [headerLabel sizeToFit];

    CGFloat headerH = headerLabel.frame.size.height;
    CGFloat totalH = headerH + kHeaderGap + bubbleH;

    if (side == BubbleSideLeft) {
        CGFloat totalW = MAX(bubbleW, headerLabel.frame.size.width) + 6;
        self.frame = CGRectMake(0, 0, totalW, totalH + 4);
        headerLabel.frame = CGRectMake(0, 0, headerLabel.frame.size.width, headerH);
    } else {
        CGFloat totalW = maxWidth;
        self.frame = CGRectMake(0, 0, totalW, totalH + 4);
        headerLabel.frame = CGRectMake(totalW - headerLabel.frame.size.width, 0,
                                       headerLabel.frame.size.width, headerH);
    }
    _totalHeight = totalH + 4;
    [self addSubview:headerLabel];

    // Aqua bubble
    UIView *bubbleContainer = [[UIView alloc] init];
    bubbleContainer.backgroundColor = [UIColor clearColor];

    if (side == BubbleSideLeft) {
        bubbleContainer.frame = CGRectMake(0, headerH + kHeaderGap, bubbleW, bubbleH);
    } else {
        bubbleContainer.frame = CGRectMake(self.frame.size.width - bubbleW, headerH + kHeaderGap, bubbleW, bubbleH);
    }

    // Shadow with explicit path (GPU-composited, no backing store)
    bubbleContainer.layer.shadowColor = [UIColor blackColor].CGColor;
    bubbleContainer.layer.shadowOffset = CGSizeMake(0, 1.5);
    bubbleContainer.layer.shadowRadius = 3.0;
    bubbleContainer.layer.shadowOpacity = 0.22;
    UIBezierPath *shadowBP = [UIBezierPath bezierPathWithRoundedRect:bubbleContainer.bounds
                                                        cornerRadius:kBubbleRadius];
    bubbleContainer.layer.shadowPath = shadowBP.CGPath;

    // Fill + rounded corners via CALayer properties (no backing store)
    CALayer *fillLayer = [CALayer layer];
    fillLayer.frame = bubbleContainer.bounds;
    fillLayer.backgroundColor = bubbleColor.CGColor;
    fillLayer.cornerRadius = kBubbleRadius;
    fillLayer.masksToBounds = YES;
    fillLayer.borderColor = [UIColor colorWithWhite:0 alpha:0.18].CGColor;
    fillLayer.borderWidth = 0.5;

    // Top shine (small fixed-height CAGradientLayer, procedural — no bitmap)
    CAGradientLayer *shine = [CAGradientLayer layer];
    shine.frame = CGRectMake(5, 1, bubbleW - 10, 11);
    shine.colors = @[(id)[UIColor colorWithWhite:1.0 alpha:0.85].CGColor,
                     (id)[UIColor colorWithWhite:1.0 alpha:0.15].CGColor];
    shine.startPoint = CGPointMake(0.5, 0);
    shine.endPoint   = CGPointMake(0.5, 1);
    shine.cornerRadius = 5;
    [fillLayer addSublayer:shine];

    // Bottom glow (small fixed-height CAGradientLayer)
    CGFloat glowH = MIN(20, bubbleH * 0.4);
    CAGradientLayer *glow = [CAGradientLayer layer];
    glow.frame = CGRectMake(0, bubbleH - glowH, bubbleW, glowH);
    glow.colors = @[(id)[UIColor colorWithWhite:1.0 alpha:0.0].CGColor,
                    (id)[UIColor colorWithWhite:1.0 alpha:0.40].CGColor];
    glow.startPoint = CGPointMake(0.5, 0);
    glow.endPoint   = CGPointMake(0.5, 1);
    [fillLayer addSublayer:glow];

    [bubbleContainer.layer addSublayer:fillLayer];

    UILabel *textLabel = [[UILabel alloc] init];
    textLabel.font = textFont;
    textLabel.text = text;
    textLabel.numberOfLines = 0;
    textLabel.lineBreakMode = NSLineBreakByWordWrapping;
    textLabel.backgroundColor = [UIColor clearColor];
    textLabel.textColor = [UIColor blackColor];
    textLabel.frame = CGRectMake(kPadH, kPadV, textSize.width, textSize.height);

    [bubbleContainer addSubview:textLabel];
    [self addSubview:bubbleContainer];
}

- (CGFloat)totalHeight
{
    return _totalHeight;
}

@end
