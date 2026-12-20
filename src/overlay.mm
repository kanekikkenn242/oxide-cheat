// language: Objective-C++, file: src/overlay.mm
// esp canvas + freecam touch surface. drawing happens on the main thread in
// drawRect, fed by the snapshot the displaylink tick refreshed this frame.
#import "overlay.h"
#import "core.h"
#import "config.h"
#import "unity_api.h"
#import <QuartzCore/QuartzCore.h>
#include <cmath>

// ---------------------------------------------------------------------------
#pragma mark - ESP

@implementation OCDESPView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.userInteractionEnabled = NO;
        self.opaque = NO;
        self.backgroundColor = UIColor.clearColor;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)refresh { [self setNeedsDisplay]; }

- (CGPoint)to_points:(Vector3)s screen_w:(int)sw screen_h:(int)sh {
    CGRect b = self.bounds;
    if (sw <= 0 || sh <= 0) return CGPointZero;
    return CGPointMake(s.x * b.size.width / (CGFloat)sw,
                       (1.0 - s.y / (CGFloat)sh) * b.size.height);
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    int sw = 0, sh = 0;
    unity::screen_size(&sw, &sh);
    if (sw <= 0 || sh <= 0) return;
    CGRect b = self.bounds;

    if (g_settings.aimbot) {
        CGFloat r = g_settings.aim_fov;
        CGPoint c = CGPointMake(b.size.width * 0.5, b.size.height * 0.5);
        CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithWhite:1.0 alpha:0.22].CGColor);
        CGContextSetLineWidth(ctx, 1.0);
        CGContextStrokeEllipseInRect(ctx, CGRectMake(c.x - r, c.y - r, r * 2, r * 2));
    }

    NSShadow* shadow = [NSShadow new];
    shadow.shadowColor = [UIColor colorWithWhite:0.0 alpha:0.8];
    shadow.shadowBlurRadius = 2.0;

    NSDictionary* text_attrs = @{
        NSFontAttributeName: [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightMedium],
        NSForegroundColorAttributeName: [UIColor colorWithRed:0.90 green:0.96 blue:1.0 alpha:0.95],
        NSShadowAttributeName: shadow
    };

    UIColor* box_color = [UIColor colorWithRed:0.88 green:0.95 blue:1.0 alpha:0.92];
    UIColor* line_color = [UIColor colorWithRed:0.88 green:0.95 blue:1.0 alpha:0.55];

    if (g_settings.esp_player) for (const PlayerView& v : players::snapshot()) {
        if (!v.visible) continue;

        CGPoint head = [self to_points:v.screen_head screen_w:sw screen_h:sh];
        CGPoint foot = [self to_points:v.screen_foot screen_w:sw screen_h:sh];

        CGFloat h = foot.y - head.y;
        if (h < 10.0 || h > b.size.height * 3.0) continue;
        CGFloat w = fmax(20.0, h * 0.42);
        CGRect box = CGRectMake(head.x - w * 0.5, head.y, w, h);

        if (g_settings.esp_box) {
            CGContextSetStrokeColorWithColor(ctx, box_color.CGColor);
            CGContextSetLineWidth(ctx, 1.6);
            CGContextStrokeRect(ctx, box);

            // corner ticks
            CGFloat t = fmin(10.0, w * 0.3);
            CGContextSetLineWidth(ctx, 2.4);
            CGContextMoveToPoint(ctx, CGRectGetMinX(box), CGRectGetMinY(box) + t);
            CGContextAddLineToPoint(ctx, CGRectGetMinX(box), CGRectGetMinY(box));
            CGContextAddLineToPoint(ctx, CGRectGetMinX(box) + t, CGRectGetMinY(box));
            CGContextMoveToPoint(ctx, CGRectGetMaxX(box) - t, CGRectGetMinY(box));
            CGContextAddLineToPoint(ctx, CGRectGetMaxX(box), CGRectGetMinY(box));
            CGContextAddLineToPoint(ctx, CGRectGetMaxX(box), CGRectGetMinY(box) + t);
            CGContextMoveToPoint(ctx, CGRectGetMinX(box), CGRectGetMaxY(box) - t);
            CGContextAddLineToPoint(ctx, CGRectGetMinX(box), CGRectGetMaxY(box));
            CGContextAddLineToPoint(ctx, CGRectGetMinX(box) + t, CGRectGetMaxY(box));
            CGContextMoveToPoint(ctx, CGRectGetMaxX(box) - t, CGRectGetMaxY(box));
            CGContextAddLineToPoint(ctx, CGRectGetMaxX(box), CGRectGetMaxY(box));
            CGContextAddLineToPoint(ctx, CGRectGetMaxX(box), CGRectGetMaxY(box) - t);
            CGContextStrokePath(ctx);
        }

        if (g_settings.esp_line) {
            CGContextSetStrokeColorWithColor(ctx, line_color.CGColor);
            CGContextSetLineWidth(ctx, 1.0);
            CGContextMoveToPoint(ctx, b.size.width * 0.5, b.size.height);
            CGContextAddLineToPoint(ctx, CGRectGetMidX(box), CGRectGetMaxY(box));
            CGContextStrokePath(ctx);
        }

        if (g_settings.esp_health && v.has_health) {
            CGFloat bar_w = 3.0, pad = 5.0;
            CGFloat bh = box.size.height;
            CGRect bg = CGRectMake(CGRectGetMinX(box) - pad - bar_w, CGRectGetMinY(box), bar_w, bh);
            CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:0.0 alpha:0.45].CGColor);
            CGContextFillRect(ctx, bg);

            float f = v.health_frac;
            UIColor* hp = [UIColor colorWithRed:(1.0 - f) * 0.95 + 0.05
                                          green:f * 0.85 + 0.10
                                           blue:0.20
                                          alpha:0.95];
            CGRect fg = CGRectMake(CGRectGetMinX(bg), CGRectGetMaxY(box) - bh * f, bar_w, bh * f);
            CGContextSetFillColorWithColor(ctx, hp.CGColor);
            CGContextFillRect(ctx, fg);
        }

        if (g_settings.esp_distance) {
            NSString* label = [NSString stringWithFormat:@"%.0fm", v.distance];
            CGPoint p = CGPointMake(CGRectGetMaxX(box) + 5.0, CGRectGetMinY(box) + 1.0);
            [label drawAtPoint:p withAttributes:text_attrs];
        }
    }

    // ---- chest + loot markers (FLUCK style: colored tag, box, distance)
    for (const EntityView& e : entities::snapshot()) {
        if (!e.visible) continue;
        BOOL is_chest = (e.kind == ENTITY_CHEST);
        if (is_chest && !g_settings.esp_chest) continue;
        if (!is_chest && !g_settings.esp_loot) continue;

        CGPoint p = [self to_points:e.screen screen_w:sw screen_h:sh];
        UIColor* color = is_chest
            ? [UIColor colorWithRed:1.00 green:0.62 blue:0.16 alpha:0.96]
            : [UIColor colorWithRed:0.34 green:0.95 blue:0.55 alpha:0.96];
        NSString* tag = is_chest ? @"CHEST" : @"LOOT";

        CGContextSetStrokeColorWithColor(ctx, color.CGColor);
        CGContextSetLineWidth(ctx, is_chest ? 1.8 : 1.4);
        CGFloat r = is_chest ? 11.0 : 6.0;
        CGContextStrokeRect(ctx, CGRectMake(p.x - r, p.y - r, r * 2.0, r * 2.0));
        if (is_chest) {
            CGContextSetFillColorWithColor(ctx, [color colorWithAlphaComponent:0.16].CGColor);
            CGContextFillRect(ctx, CGRectMake(p.x - r, p.y - r, r * 2.0, r * 2.0));
            CGContextSetFillColorWithColor(ctx, color.CGColor);
            CGContextFillEllipseInRect(ctx, CGRectMake(p.x - 2.0, p.y - 2.0, 4.0, 4.0));
        }

        NSDictionary* marker_attrs = @{
            NSFontAttributeName: [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightBold],
            NSForegroundColorAttributeName: color,
            NSShadowAttributeName: shadow
        };
        NSString* label = g_settings.esp_distance
            ? [NSString stringWithFormat:@"%@ %.0fm", tag, e.distance]
            : tag;
        [label drawAtPoint:CGPointMake(p.x + r + 3.0, p.y - 7.0) withAttributes:marker_attrs];
    }
}

@end

// ---------------------------------------------------------------------------
#pragma mark - Freecam input

@implementation OCDFreecamView {
    CGPoint   _stick_center;
    CGFloat   _stick_radius;
    UITouch*  _stick_touch;
    CGPoint   _knob_offset;
    UITouch*  _look_touch;
    CGPoint   _look_last;
    UIButton* _up_button;
    UIButton* _down_button;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;

    self.backgroundColor = UIColor.clearColor;
    self.opaque = NO;
    self.multipleTouchEnabled = YES;

    _up_button = [self make_button:@"\u25B2"];
    _down_button = [self make_button:@"\u25BC"];
    [_up_button addTarget:self action:@selector(on_vertical_down:) forControlEvents:UIControlEventTouchDown];
    [_down_button addTarget:self action:@selector(on_vertical_down:) forControlEvents:UIControlEventTouchDown];
    [_up_button addTarget:self action:@selector(on_vertical_up:) forControlEvents:
        UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [_down_button addTarget:self action:@selector(on_vertical_up:) forControlEvents:
        UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];

    [self addSubview:_up_button];
    [self addSubview:_down_button];
    [self resetInput];
    return self;
}

- (UIButton*)make_button:(NSString*)title {
    UIButton* b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(0, 0, 50, 50);
    b.backgroundColor = [UIColor colorWithWhite:0.05 alpha:0.35];
    b.layer.cornerRadius = 12.0;
    b.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.25].CGColor;
    b.layer.borderWidth = 1.0;
    b.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    [b setTitleColor:[UIColor colorWithWhite:1.0 alpha:0.9] forState:UIControlStateNormal];
    [b setTitle:title forState:UIControlStateNormal];
    return b;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    _stick_center = CGPointMake(90.0, b.size.height - 120.0);
    _stick_radius = 62.0;
    _up_button.frame   = CGRectMake(b.size.width - 74.0, b.size.height - 190.0, 50, 50);
    _down_button.frame = CGRectMake(b.size.width - 74.0, b.size.height - 128.0, 50, 50);
}

- (void)resetInput {
    _knob_offset = CGPointZero;
    _stick_touch = nil;
    _look_touch = nil;
    freecam::set_stick(0, 0);
    freecam::set_vertical(0);
    [self setNeedsDisplay];
}

- (void)on_vertical_down:(UIButton*)sender {
    freecam::set_vertical(sender == _up_button ? 1.0f : -1.0f);
}

- (void)on_vertical_up:(UIButton*)sender {
    freecam::set_vertical(0.0f);
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:1.0 alpha:0.06].CGColor);
    CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithWhite:1.0 alpha:0.22].CGColor);
    CGContextSetLineWidth(ctx, 1.2);
    CGRect base = CGRectMake(_stick_center.x - _stick_radius, _stick_center.y - _stick_radius,
                             _stick_radius * 2, _stick_radius * 2);
    CGContextFillEllipseInRect(ctx, base);
    CGContextStrokeEllipseInRect(ctx, base);

    CGPoint knob = CGPointMake(_stick_center.x + _knob_offset.x,
                               _stick_center.y + _knob_offset.y);
    CGRect kr = CGRectMake(knob.x - 26, knob.y - 26, 52, 52);
    CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:1.0 alpha:0.20].CGColor);
    CGContextFillEllipseInRect(ctx, kr);
    CGContextStrokeEllipseInRect(ctx, kr);
}

- (void)touchesBegan:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    for (UITouch* t in touches) {
        CGPoint p = [t locationInView:self];
        CGFloat dx = p.x - _stick_center.x;
        CGFloat dy = p.y - _stick_center.y;
        if (!_stick_touch && hypot(dx, dy) < _stick_radius * 1.4) {
            _stick_touch = t;
            [self update_stick:p];
        } else if (!_look_touch) {
            _look_touch = t;
            _look_last = p;
        }
    }
}

- (void)touchesMoved:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    for (UITouch* t in touches) {
        CGPoint p = [t locationInView:self];
        if (t == _stick_touch) {
            [self update_stick:p];
        } else if (t == _look_touch) {
            freecam::add_look(p.x - _look_last.x, p.y - _look_last.y);
            _look_last = p;
        }
    }
}

- (void)touchesEnded:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    [self release_touches:touches];
}

- (void)touchesCancelled:(NSSet<UITouch*>*)touches withEvent:(UIEvent*)event {
    [self release_touches:touches];
}

- (void)release_touches:(NSSet<UITouch*>*)touches {
    for (UITouch* t in touches) {
        if (t == _stick_touch) {
            _stick_touch = nil;
            _knob_offset = CGPointZero;
            freecam::set_stick(0, 0);
            [self setNeedsDisplay];
        } else if (t == _look_touch) {
            _look_touch = nil;
        }
    }
}

- (void)update_stick:(CGPoint)p {
    CGFloat dx = p.x - _stick_center.x;
    CGFloat dy = p.y - _stick_center.y;
    CGFloat len = hypot(dx, dy);
    if (len > _stick_radius) {
        dx = dx / len * _stick_radius;
        dy = dy / len * _stick_radius;
    }
    _knob_offset = CGPointMake(dx, dy);
    freecam::set_stick(dx / _stick_radius, dy / _stick_radius);
    [self setNeedsDisplay];
}

@end
