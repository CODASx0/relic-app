#import "BubbleView.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kBubbleRadius  = 16.0;
static const CGFloat kPadH          = 12.0;
static const CGFloat kPadV          = 8.0;
static const CGFloat kMinBubbleH    = 30.0;
static const CGFloat kHeaderGap     = 4.5;
static const CGFloat kHeaderPadV    = 2.0;
static const CGFloat kNameFontSize  = 11.0;
static const CGFloat kTextFontSize  = 13.0;

static UIFont *RelicBubbleNameFont(void)
{
    static UIFont *font = nil;
    if (!font) font = [UIFont systemFontOfSize:kNameFontSize];
    return font;
}

static UIFont *RelicBubbleTextFont(void)
{
    static UIFont *font = nil;
    if (!font) font = [UIFont systemFontOfSize:kTextFontSize];
    return font;
}

static CGSize RelicBubbleTextSize(NSString *text, CGFloat maxWidth)
{
    NSString *safeText = text ?: @"";
    CGSize measured = [safeText sizeWithFont:RelicBubbleTextFont()
                           constrainedToSize:CGSizeMake(maxWidth, CGFLOAT_MAX)
                               lineBreakMode:NSLineBreakByWordWrapping];
    measured.width = ceilf(measured.width);
    measured.height = ceilf(measured.height);
    return measured;
}

static CGFloat RelicBubbleHeaderHeight(void)
{
    static CGFloat height = 0.0f;
    if (height <= 0.0f) {
        height = ceilf([@"X" sizeWithFont:RelicBubbleNameFont()].height) + kHeaderPadV;
    }
    return height;
}

#pragma mark - BubbleView

@implementation BubbleView {
    CGFloat _totalHeight;
    UILabel *_headerLabel;
    UIView *_bubbleContainer;
    CALayer *_fillLayer;
    CAGradientLayer *_shineLayer;
    UILabel *_textLabel;
}

+ (CGFloat)heightForText:(NSString *)text sender:(NSString *)sender maxWidth:(CGFloat)maxWidth
{
    CGFloat textMaxW = maxWidth * 0.9f - kPadH * 2.0f;
    CGSize textSize = RelicBubbleTextSize(text, textMaxW);
    CGFloat bubbleH = MAX(textSize.height + kPadV * 2.0f, kMinBubbleH);
    return RelicBubbleHeaderHeight() + kHeaderGap + bubbleH + 4.0f;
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
        [v configureWithSender:sender time:time text:text side:side color:color maxWidth:maxWidth];
    }
    return v;
}

- (id)init
{
    self = [super initWithFrame:CGRectZero];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;

        _headerLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _headerLabel.backgroundColor = [UIColor clearColor];
        _headerLabel.opaque = NO;
        [self addSubview:_headerLabel];

        _bubbleContainer = [[UIView alloc] initWithFrame:CGRectZero];
        _bubbleContainer.backgroundColor = [UIColor clearColor];
        _bubbleContainer.opaque = NO;
        _bubbleContainer.layer.shadowColor = [UIColor blackColor].CGColor;
        _bubbleContainer.layer.shadowOffset = CGSizeMake(0, 1.0f);
        _bubbleContainer.layer.shadowRadius = 2.0f;
        _bubbleContainer.layer.shadowOpacity = 0.16f;
        _bubbleContainer.layer.shouldRasterize = YES;
        _bubbleContainer.layer.rasterizationScale = [[UIScreen mainScreen] scale];
        [self addSubview:_bubbleContainer];

        _fillLayer = [CALayer layer];
        _fillLayer.cornerRadius = kBubbleRadius;
        _fillLayer.masksToBounds = YES;
        _fillLayer.borderColor = [UIColor colorWithWhite:0 alpha:0.16].CGColor;
        _fillLayer.borderWidth = 0.5f;
        [_bubbleContainer.layer addSublayer:_fillLayer];

        _shineLayer = [CAGradientLayer layer];
        _shineLayer.startPoint = CGPointMake(0.5f, 0.0f);
        _shineLayer.endPoint = CGPointMake(0.5f, 1.0f);
        _shineLayer.colors = @[
            (id)[UIColor colorWithWhite:1.0 alpha:0.78].CGColor,
            (id)[UIColor colorWithWhite:1.0 alpha:0.22].CGColor,
            (id)[UIColor colorWithWhite:1.0 alpha:0.0].CGColor
        ];
        _shineLayer.locations = @[@0.0f, @0.62f, @1.0f];
        [_fillLayer addSublayer:_shineLayer];

        _textLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _textLabel.font = RelicBubbleTextFont();
        _textLabel.numberOfLines = 0;
        _textLabel.lineBreakMode = NSLineBreakByWordWrapping;
        _textLabel.backgroundColor = [UIColor clearColor];
        _textLabel.opaque = NO;
        _textLabel.textColor = [UIColor blackColor];
        [_bubbleContainer addSubview:_textLabel];
    }
    return self;
}

- (void)configureWithSender:(NSString *)sender
                       time:(NSString *)time
                       text:(NSString *)text
                       side:(BubbleSide)side
                      color:(UIColor *)color
                   maxWidth:(CGFloat)maxWidth
{
    UIFont *nameFont = RelicBubbleNameFont();
    UIColor *nameColor = [UIColor colorWithRed:0.40f green:0.40f blue:0.40f alpha:1.0f];
    UIColor *timeColor = [UIColor colorWithRed:0.62f green:0.62f blue:0.62f alpha:1.0f];

    NSString *safeSender = sender ?: @"";
    NSString *safeTime = time ?: @"";
    NSString *safeText = text ?: @"";
    UIColor *bubbleColor = color ?: [UIColor whiteColor];

    CGFloat textMaxW = maxWidth * 0.9f - kPadH * 2.0f;
    CGSize textSize = RelicBubbleTextSize(safeText, textMaxW);
    CGFloat bubbleW = textSize.width + kPadH * 2.0f;
    CGFloat bubbleH = MAX(textSize.height + kPadV * 2.0f, kMinBubbleH);
    CGFloat headerH = RelicBubbleHeaderHeight();

    NSString *header = [safeTime length] > 0
        ? [NSString stringWithFormat:@"%@  %@", safeSender, safeTime]
        : safeSender;
    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] initWithString:header];
    if ([safeSender length] > 0) {
        [attr addAttribute:NSFontAttributeName value:nameFont range:NSMakeRange(0, [safeSender length])];
        [attr addAttribute:NSForegroundColorAttributeName value:nameColor range:NSMakeRange(0, [safeSender length])];
    }
    if ([safeTime length] > 0) {
        NSRange timeRange = NSMakeRange([safeSender length] + 2, [safeTime length]);
        [attr addAttribute:NSFontAttributeName value:nameFont range:timeRange];
        [attr addAttribute:NSForegroundColorAttributeName value:timeColor range:timeRange];
    }
    _headerLabel.attributedText = attr;
    [_headerLabel sizeToFit];
    CGFloat measuredHeaderHeight = ceilf(_headerLabel.frame.size.height) + kHeaderPadV;
    CGFloat actualHeaderH = MAX(headerH, measuredHeaderHeight);
    CGFloat totalH = actualHeaderH + kHeaderGap + bubbleH;

    CGFloat totalW = (side == BubbleSideLeft)
        ? MAX(bubbleW, _headerLabel.frame.size.width) + 6.0f
        : maxWidth;

    self.frame = CGRectMake(0, 0, totalW, totalH + 4.0f);
    _totalHeight = totalH + 4.0f;

    if (side == BubbleSideLeft) {
        _headerLabel.frame = CGRectMake(0, 0, _headerLabel.frame.size.width, actualHeaderH);
        _bubbleContainer.frame = CGRectMake(0, actualHeaderH + kHeaderGap, bubbleW, bubbleH);
    } else {
        _headerLabel.frame = CGRectMake(totalW - _headerLabel.frame.size.width, 0,
                                        _headerLabel.frame.size.width, actualHeaderH);
        _bubbleContainer.frame = CGRectMake(totalW - bubbleW, actualHeaderH + kHeaderGap, bubbleW, bubbleH);
    }

    _bubbleContainer.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_bubbleContainer.bounds
                                                                   cornerRadius:kBubbleRadius].CGPath;

    _fillLayer.frame = _bubbleContainer.bounds;
    _fillLayer.backgroundColor = bubbleColor.CGColor;

    CGFloat shineHeight = MIN(14.0f, MAX(8.0f, bubbleH * 0.28f));
    _shineLayer.frame = CGRectMake(0.5f, 0.5f, bubbleW - 1.0f, shineHeight);

    _textLabel.text = safeText;
    _textLabel.frame = CGRectMake(kPadH, kPadV, textSize.width, textSize.height);
}

- (CGFloat)totalHeight
{
    return _totalHeight;
}

@end
