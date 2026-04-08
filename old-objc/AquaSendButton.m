#import "AquaSendButton.h"
#import <QuartzCore/QuartzCore.h>

@interface AquaSendButtonLayer : CALayer
@end

@implementation AquaSendButtonLayer

- (void)drawInContext:(CGContextRef)ctx
{
    CGRect bounds = self.bounds;
    CGFloat w = bounds.size.width;
    CGFloat h = bounds.size.height;
    CGFloat r = h / 2.0;

    CGPathRef rr = [self newPillPath:bounds];

    // Background gradient (lime-200 to lime-300)
    // rgba(217, 249, 157, 0.9) to rgba(190, 227, 120, 0.9)
    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, rr);
    CGContextClip(ctx);
    
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGFloat bgColors[] = {
        217/255.0, 249/255.0, 157/255.0, 0.9,
        190/255.0, 227/255.0, 120/255.0, 0.9,
    };
    CGFloat locs[] = {0.0, 1.0};
    CGGradientRef bgGrad = CGGradientCreateWithColorComponents(cs, bgColors, locs, 2);
    CGContextDrawLinearGradient(ctx, bgGrad, CGPointMake(0, 0), CGPointMake(0, h), 0);
    CGGradientRelease(bgGrad);
    
    // inset 0 0 0 0.5px rgba(0,0,0,0.48)
    CGRect strokeRect = CGRectInset(bounds, 0.25, 0.25);
    CGPathRef strokeRR = [self newPillPath:strokeRect];
    CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithWhite:0 alpha:0.48].CGColor);
    CGContextSetLineWidth(ctx, 0.5);
    CGContextAddPath(ctx, strokeRR);
    CGContextStrokePath(ctx);
    CGPathRelease(strokeRR);

    // inset 0 0 0 1px rgba(0,0,0,0.08)
    CGContextSaveGState(ctx);
    CGRect outlineRect = CGRectInset(bounds, 0.5, 0.5);
    CGPathRef outlineRR = [self newPillPath:outlineRect];
    CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithWhite:0 alpha:0.08].CGColor);
    CGContextSetLineWidth(ctx, 1.0);
    CGContextAddPath(ctx, outlineRR);
    CGContextStrokePath(ctx);
    CGPathRelease(outlineRR);
    CGContextRestoreGState(ctx);

    // inset 0 1px 2px rgba(0,0,0,0.4)
    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, rr);
    CGContextClip(ctx);
    CGColorRef black04 = [UIColor colorWithWhite:0 alpha:0.4].CGColor;
    CGContextSetShadowWithColor(ctx, CGSizeMake(0, 1), 2, black04);
    CGMutablePathRef invertPath = CGPathCreateMutable();
    CGPathAddRect(invertPath, NULL, CGRectInset(bounds, -20, -20));
    CGPathAddPath(invertPath, NULL, rr);
    CGContextSetFillColorWithColor(ctx, black04);
    CGContextAddPath(ctx, invertPath);
    CGContextEOFillPath(ctx);
    CGPathRelease(invertPath);
    CGContextRestoreGState(ctx);
    
    // inset 0 2px 3px 1px rgba(217, 249, 157, 0.5) (approximate)
    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, rr);
    CGContextClip(ctx);
    CGColorRef lime05 = [UIColor colorWithRed:217/255.0 green:249/255.0 blue:157/255.0 alpha:0.5].CGColor;
    CGContextSetShadowWithColor(ctx, CGSizeMake(0, 2), 3, lime05);
    CGMutablePathRef invertPath2 = CGPathCreateMutable();
    CGPathAddRect(invertPath2, NULL, CGRectInset(bounds, -20, -20));
    CGRect smallerRect = CGRectInset(bounds, 1, 1);
    CGPathAddPath(invertPath2, NULL, [self newPillPath:smallerRect]);
    CGContextSetFillColorWithColor(ctx, lime05);
    CGContextAddPath(ctx, invertPath2);
    CGContextEOFillPath(ctx);
    CGPathRelease(invertPath2);
    CGContextRestoreGState(ctx);

    CGContextRestoreGState(ctx); // end main clip

    // Top shine
    // top: "2px", height: "30%", width: "calc(100% - 16px)"
    CGContextSaveGState(ctx);
    CGFloat shineW = w - 16;
    CGRect shineRect = CGRectMake((w - shineW)/2, 2, shineW, h * 0.3);
    CGPathRef shinePath = [self newRoundedRectPath:shineRect topRadius:12 bottomRadius:4];
    CGContextAddPath(ctx, shinePath);
    CGContextClip(ctx);
    
    CGFloat shineColors[] = {
        1, 1, 1, 0.9,
        1, 1, 1, 0.25,
    };
    CGGradientRef shineGrad = CGGradientCreateWithColorComponents(cs, shineColors, locs, 2);
    CGContextDrawLinearGradient(ctx, shineGrad, CGPointMake(0, 2), CGPointMake(0, 2 + h * 0.3), 0);
    CGGradientRelease(shineGrad);
    CGPathRelease(shinePath);
    CGContextRestoreGState(ctx);

    // Bottom glow removed

    CGColorSpaceRelease(cs);
    CGPathRelease(rr);
}

- (CGPathRef)newPillPath:(CGRect)rect
{
    CGMutablePathRef p = CGPathCreateMutable();
    CGFloat r = rect.size.height / 2.0;
    CGFloat minX = CGRectGetMinX(rect), maxX = CGRectGetMaxX(rect);
    CGFloat minY = CGRectGetMinY(rect), maxY = CGRectGetMaxY(rect);
    CGPathMoveToPoint(p, NULL, minX + r, minY);
    CGPathAddArcToPoint(p, NULL, maxX, minY, maxX, minY + r, r);
    CGPathAddArcToPoint(p, NULL, maxX, maxY, maxX - r, maxY, r);
    CGPathAddArcToPoint(p, NULL, minX, maxY, minX, maxY - r, r);
    CGPathAddArcToPoint(p, NULL, minX, minY, minX + r, minY, r);
    CGPathCloseSubpath(p);
    return p;
}

- (CGPathRef)newRoundedRectPath:(CGRect)rect topRadius:(CGFloat)tr bottomRadius:(CGFloat)br
{
    CGMutablePathRef p = CGPathCreateMutable();
    CGFloat minX = CGRectGetMinX(rect), maxX = CGRectGetMaxX(rect);
    CGFloat minY = CGRectGetMinY(rect), maxY = CGRectGetMaxY(rect);
    CGPathMoveToPoint(p, NULL, minX + tr, minY);
    CGPathAddArcToPoint(p, NULL, maxX, minY, maxX, minY + tr, tr);
    CGPathAddArcToPoint(p, NULL, maxX, maxY, maxX - br, maxY, br);
    CGPathAddArcToPoint(p, NULL, minX, maxY, minX, maxY - br, br);
    CGPathAddArcToPoint(p, NULL, minX, minY, minX + tr, minY, tr);
    CGPathCloseSubpath(p);
    return p;
}

@end

@implementation AquaSendButton {
    AquaSendButtonLayer *_bgLayer;
    UILabel *_iconLabel;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        
        // Outer drop shadow
        // 0 2px 3px rgba(0,0,0,0.2), 0 1px 1px rgba(0,0,0,0.3)
        self.layer.shadowColor = [UIColor blackColor].CGColor;
        self.layer.shadowOffset = CGSizeMake(0, 2);
        self.layer.shadowRadius = 3;
        self.layer.shadowOpacity = 0.2;
        
        _bgLayer = [AquaSendButtonLayer layer];
        _bgLayer.contentsScale = [[UIScreen mainScreen] scale];
        [self.layer addSublayer:_bgLayer];
        
        _iconLabel = [[UILabel alloc] init];
        _iconLabel.backgroundColor = [UIColor clearColor];
        _iconLabel.textColor = [UIColor colorWithWhite:0 alpha:0.7];
        _iconLabel.text = @"\xE5\x8F\x91\xE9\x80\x81"; // "发送"
        _iconLabel.font = [UIFont boldSystemFontOfSize:14];
        _iconLabel.textAlignment = NSTextAlignmentCenter;
        
        [self addSubview:_iconLabel];
    }
    return self;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    if (!CGRectEqualToRect(_bgLayer.frame, self.bounds)) {
        _bgLayer.frame = self.bounds;
        [_bgLayer setNeedsDisplay];
    }
    _iconLabel.frame = self.bounds;
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    if (highlighted) {
        self.transform = CGAffineTransformMakeScale(0.95, 0.95);
        _bgLayer.opacity = 0.8;
    } else {
        self.transform = CGAffineTransformIdentity;
        _bgLayer.opacity = 1.0;
    }
}

@end
