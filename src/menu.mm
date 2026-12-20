// language: Objective-C++, file: src/menu.mm
// floating handle + slide-in panel. lives in a pass-through UIWindow above
// the Unity view, so taps outside the controls still reach the game.
#import <UIKit/UIKit.h>
#import "core.h"
#import "config.h"
#import "overlay.h"
#import "unity_api.h"
#include <math.h>

typedef NS_ENUM(NSInteger, OCDTag) {
    SW_ESP_PLAYER = 110, SW_ESP_BOX = 100, SW_ESP_LINE, SW_ESP_DIST, SW_ESP_HP,
    SW_ESP_CHEST = 111, SW_ESP_LOOT = 112,
    SW_AIMBOT = 120,
    SW_FREECAM = 130,
    SL_FOV = 200, SL_SMOOTH, SL_SPEED, SL_ENTITY_DIST,
    BT_DUMP = 300, BT_RESET
};

@interface OCDFloatingWindow : UIWindow
@end

@implementation OCDFloatingWindow
- (UIView*)hitTest:(CGPoint)point withEvent:(UIEvent*)event {
    UIView* v = [super hitTest:point withEvent:event];
    if (v == self.rootViewController.view) return nil;   // pass through to Unity
    return v;
}
@end

@interface OCDMenuController : NSObject
@property (nonatomic, strong) UIWindow*        window;
@property (nonatomic, strong) OCDESPView*      esp_view;
@property (nonatomic, strong) OCDFreecamView*  freecam_view;
@property (nonatomic, strong) UIButton*        fab;
@property (nonatomic, strong) UIView*          panel;
@property (nonatomic, strong) UILabel*         fov_label;
@property (nonatomic, strong) UILabel*         smooth_label;
@property (nonatomic, strong) UILabel*         speed_label;
@property (nonatomic, strong) UILabel*         entity_label;
+ (instancetype)shared;
- (void)install;
- (void)tick:(CADisplayLink*)link;
@end

@implementation OCDMenuController

+ (instancetype)shared {
    static OCDMenuController* inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [OCDMenuController new]; });
    return inst;
}

// ---------------------------------------------------------------------------
#pragma mark - install

- (void)install {
    if (self.window) return;

    UIWindowScene* scene = nil;
    for (UIScene* s in UIApplication.sharedApplication.connectedScenes) {
        if ([s isKindOfClass:UIWindowScene.class]) { scene = (UIWindowScene*)s; break; }
    }

    CGRect bounds = UIScreen.mainScreen.bounds;
    self.window = [[OCDFloatingWindow alloc] initWithFrame:bounds];
    if (scene) self.window.windowScene = scene;
    self.window.windowLevel = UIWindowLevelAlert - 1.0;
    self.window.backgroundColor = UIColor.clearColor;
    self.window.opaque = NO;

    UIViewController* root = [UIViewController new];
    root.view.backgroundColor = UIColor.clearColor;
    self.window.rootViewController = root;

    self.esp_view = [[OCDESPView alloc] initWithFrame:root.view.bounds];
    self.esp_view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [root.view addSubview:self.esp_view];

    self.freecam_view = [[OCDFreecamView alloc] initWithFrame:root.view.bounds];
    self.freecam_view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.freecam_view.hidden = YES;
    self.freecam_view.userInteractionEnabled = NO;
    [root.view addSubview:self.freecam_view];

    self.fab = [UIButton buttonWithType:UIButtonTypeCustom];
    self.fab.frame = CGRectMake(bounds.size.width - 66, bounds.size.height * 0.5 - 27, 54, 54);
    self.fab.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin
                              | UIViewAutoresizingFlexibleBottomMargin;
    self.fab.layer.cornerRadius = 27;
    self.fab.layer.borderWidth = 1.0;
    self.fab.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
    self.fab.backgroundColor = [UIColor colorWithWhite:0.03 alpha:0.55];
    self.fab.titleLabel.font = [UIFont monospacedSystemFontOfSize:15 weight:UIFontWeightBold];
    [self.fab setTitle:@"OX" forState:UIControlStateNormal];
    [self.fab setTitleColor:[UIColor colorWithWhite:0.95 alpha:1.0] forState:UIControlStateNormal];
    [self.fab addTarget:self action:@selector(toggle_panel) forControlEvents:UIControlEventTouchUpInside];
    [root.view addSubview:self.fab];

    UIPanGestureRecognizer* drag = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag_fab:)];
    [self.fab addGestureRecognizer:drag];

    self.window.hidden = NO;
    NSLog(@"[OCD] menu installed");
}

- (void)drag_fab:(UIPanGestureRecognizer*)g {
    UIView* v = g.view;
    CGPoint t = [g translationInView:v.superview];
    v.center = CGPointMake(v.center.x + t.x, v.center.y + t.y);
    [g setTranslation:CGPointZero inView:v.superview];
}

// ---------------------------------------------------------------------------
#pragma mark - panel

- (void)toggle_panel {
    if (!self.panel) [self build_panel];

    BOOL open = self.panel.superview == nil;
    if (open) {
        [self.window.rootViewController.view addSubview:self.panel];
        self.panel.alpha = 0.0;
        self.panel.transform = CGAffineTransformMakeScale(0.94, 0.94);
    }

    [UIView animateWithDuration:0.18 animations:^{
        self.panel.alpha = open ? 1.0 : 0.0;
        self.panel.transform = open ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.94, 0.94);
    } completion:^(BOOL finished) {
        if (!open) [self.panel removeFromSuperview];
    }];
}

- (BOOL)panel_open { return self.panel.superview != nil; }

- (UIView*)section:(NSString*)title {
    UIView* wrap = [UIView new];
    UILabel* l = [UILabel new];
    l.text = title;
    l.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightSemibold];
    l.textColor = [UIColor colorWithRed:0.55 green:0.78 blue:0.90 alpha:1.0];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:2],
        [l.centerYAnchor constraintEqualToAnchor:wrap.centerYAnchor],
    ]];
    return wrap;
}

- (UIView*)switch_row:(NSString*)title tag:(NSInteger)tag on:(BOOL)on {
    UIView* row = [UIView new];
    UILabel* l = [UILabel new];
    l.text = title;
    l.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightRegular];
    l.textColor = [UIColor colorWithWhite:0.93 alpha:1.0];
    l.translatesAutoresizingMaskIntoConstraints = NO;

    UISwitch* sw = [[UISwitch alloc] initWithFrame:CGRectZero];
    sw.tag = tag;
    sw.on = on;
    sw.transform = CGAffineTransformMakeScale(0.78, 0.78);
    sw.translatesAutoresizingMaskIntoConstraints = NO;
    if (@available(iOS 13.0, *)) sw.onTintColor = [UIColor colorWithRed:0.25 green:0.55 blue:0.95 alpha:1.0];
    [sw addTarget:self action:@selector(on_switch:) forControlEvents:UIControlEventValueChanged];

    [row addSubview:l];
    [row addSubview:sw];
    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintEqualToConstant:34],
        [l.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:2],
        [l.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [sw.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:4],
        [sw.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
    ]];
    return row;
}

- (UIView*)slider_row:(NSString*)title tag:(NSInteger)tag
                  min:(float)min max:(float)max value:(float)value
                label:(UILabel* __strong*)out_label decimals:(BOOL)decimals {
    UIView* row = [UIView new];

    UILabel* l = [UILabel new];
    l.text = title;
    l.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    l.textColor = [UIColor colorWithWhite:0.88 alpha:1.0];

    UILabel* val = [UILabel new];
    val.text = decimals ? [NSString stringWithFormat:@"%.1f", value]
                        : [NSString stringWithFormat:@"%.0f", value];
    val.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightMedium];
    val.textColor = [UIColor colorWithWhite:0.65 alpha:1.0];
    val.textAlignment = NSTextAlignmentRight;
    *out_label = val;

    UISlider* s = [UISlider new];
    s.tag = tag;
    s.minimumValue = min;
    s.maximumValue = max;
    s.value = value;
    if (@available(iOS 13.0, *)) s.minimumTrackTintColor = [UIColor colorWithRed:0.25 green:0.55 blue:0.95 alpha:1.0];
    [s addTarget:self action:@selector(on_slider:) forControlEvents:UIControlEventValueChanged];

    [row addSubview:l];
    [row addSubview:val];
    [row addSubview:s];
    for (UIView* v in row.subviews) v.translatesAutoresizingMaskIntoConstraints = NO;

    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintEqualToConstant:50],
        [l.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:2],
        [l.topAnchor constraintEqualToAnchor:row.topAnchor constant:1],
        [val.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:2],
        [val.centerYAnchor constraintEqualToAnchor:l.centerYAnchor],
        [val.widthAnchor constraintEqualToConstant:44],
        [s.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:2],
        [s.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-2],
        [s.bottomAnchor constraintEqualToAnchor:row.bottomAnchor constant:-2],
    ]];
    return row;
}

- (UIButton*)text_button:(NSString*)title tag:(NSInteger)tag {
    UIButton* b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.tag = tag;
    b.titleLabel.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightSemibold];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[UIColor colorWithWhite:0.85 alpha:1.0] forState:UIControlStateNormal];
    b.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.06];
    b.layer.cornerRadius = 8;
    b.layer.borderWidth = 1;
    b.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.14].CGColor;
    [b.heightAnchor constraintEqualToConstant:34].active = YES;
    [b addTarget:self action:@selector(on_button:) forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)build_panel {
    CGFloat width = 300.0;
    CGFloat max_h = UIScreen.mainScreen.bounds.size.height - 120.0;
    CGFloat height = fmin(max_h, 720.0);

    UIView* panel = [UIView new];
    panel.frame = CGRectMake((UIScreen.mainScreen.bounds.size.width - width) * 0.5,
                             (UIScreen.mainScreen.bounds.size.height - height) * 0.5,
                             width, height);
    panel.backgroundColor = [UIColor colorWithWhite:0.045 alpha:0.92];
    panel.layer.cornerRadius = 16;
    panel.layer.borderWidth = 1;
    panel.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.16].CGColor;
    self.panel = panel;

    UIScrollView* scroll = [[UIScrollView alloc] initWithFrame:panel.bounds];
    scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    scroll.showsVerticalScrollIndicator = NO;
    [panel addSubview:scroll];

    UIStackView* stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 6;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-16],
        [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:16],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-16],
        [stack.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-32],
    ]];

    UILabel* title = [UILabel new];
    title.text = [NSString stringWithFormat:@"FLUCK  //  OXIDE  v%s", OCD_VERSION];
    title.font = [UIFont monospacedSystemFontOfSize:15 weight:UIFontWeightBold];
    title.textColor = [UIColor colorWithWhite:0.95 alpha:1.0];
    [stack addArrangedSubview:title];

    [stack addArrangedSubview:[self section:@"ESP PLAYER"]];
    [stack addArrangedSubview:[self switch_row:@"ESP PLAYER" tag:SW_ESP_PLAYER on:g_settings.esp_player]];
    [stack addArrangedSubview:[self switch_row:@"Boxes" tag:SW_ESP_BOX on:g_settings.esp_box]];
    [stack addArrangedSubview:[self switch_row:@"Snaplines" tag:SW_ESP_LINE on:g_settings.esp_line]];
    [stack addArrangedSubview:[self switch_row:@"Distance" tag:SW_ESP_DIST on:g_settings.esp_distance]];
    [stack addArrangedSubview:[self switch_row:@"Health bar" tag:SW_ESP_HP on:g_settings.esp_health]];

    [stack addArrangedSubview:[self section:@"ESP CHEST"]];
    [stack addArrangedSubview:[self switch_row:@"ESP CHEST" tag:SW_ESP_CHEST on:g_settings.esp_chest]];

    [stack addArrangedSubview:[self section:@"ESP LOOT"]];
    [stack addArrangedSubview:[self switch_row:@"ESP LOOT" tag:SW_ESP_LOOT on:g_settings.esp_loot]];
    [stack addArrangedSubview:[self slider_row:@"Range" tag:SL_ENTITY_DIST min:20 max:300
                                        value:g_settings.entity_dist label:&_entity_label decimals:NO]];

    [stack addArrangedSubview:[self section:@"AIMBOT / AIM FOV"]];
    [stack addArrangedSubview:[self switch_row:@"Aimbot" tag:SW_AIMBOT on:g_settings.aimbot]];
    [stack addArrangedSubview:[self slider_row:@"Aim FOV" tag:SL_FOV min:30 max:400
                                        value:g_settings.aim_fov label:&_fov_label decimals:NO]];
    [stack addArrangedSubview:[self slider_row:@"Smoothing" tag:SL_SMOOTH min:1 max:20
                                        value:g_settings.aim_smooth label:&_smooth_label decimals:NO]];

    [stack addArrangedSubview:[self section:@"FREECAM"]];
    [stack addArrangedSubview:[self switch_row:@"Detach camera" tag:SW_FREECAM on:g_settings.freecam]];
    [stack addArrangedSubview:[self slider_row:@"Speed" tag:SL_SPEED min:1 max:20
                                        value:g_settings.freecam_speed label:&_speed_label decimals:YES]];

    [stack addArrangedSubview:[self section:@"DIAGNOSTICS"]];
    [stack addArrangedSubview:[self text_button:@"DUMP PLAYER CLASSES" tag:BT_DUMP]];
    [stack addArrangedSubview:[self text_button:@"RESET SETTINGS" tag:BT_RESET]];

    UILabel* hint = [UILabel new];
    hint.text = @"chest/loot class names come from config.h -- dump first, edit, rebuild";
    hint.font = [UIFont systemFontOfSize:10 weight:UIFontWeightRegular];
    hint.textColor = [UIColor colorWithWhite:0.45 alpha:1.0];
    hint.numberOfLines = 2;
    [stack addArrangedSubview:hint];
}

// ---------------------------------------------------------------------------
#pragma mark - actions

- (void)on_switch:(UISwitch*)sw {
    switch (sw.tag) {
        case SW_ESP_PLAYER:     g_settings.esp_player = sw.on; break;
        case SW_ESP_CHEST:      g_settings.esp_chest = sw.on; break;
        case SW_ESP_LOOT:       g_settings.esp_loot = sw.on; break;
        case SW_ESP_BOX:        g_settings.esp_box = sw.on; break;
        case SW_ESP_LINE:       g_settings.esp_line = sw.on; break;
        case SW_ESP_DIST:       g_settings.esp_distance = sw.on; break;
        case SW_ESP_HP:         g_settings.esp_health = sw.on; break;
        case SW_AIMBOT:         g_settings.aimbot = sw.on; break;
        case SW_FREECAM:
            g_settings.freecam = sw.on;
            freecam::enable(sw.on);
            self.freecam_view.hidden = !sw.on;
            self.freecam_view.userInteractionEnabled = sw.on;
            if (sw.on) [self.freecam_view resetInput];
            break;
        default: break;
    }
    ocd::settings_save();
}

- (void)on_slider:(UISlider*)s {
    switch (s.tag) {
        case SL_FOV:
            g_settings.aim_fov = s.value;
            self.fov_label.text = [NSString stringWithFormat:@"%.0f", s.value];
            break;
        case SL_SMOOTH:
            g_settings.aim_smooth = s.value;
            self.smooth_label.text = [NSString stringWithFormat:@"%.0f", s.value];
            break;
        case SL_SPEED:
            g_settings.freecam_speed = s.value;
            self.speed_label.text = [NSString stringWithFormat:@"%.1f", s.value];
            break;
        case SL_ENTITY_DIST:
            g_settings.entity_dist = s.value;
            self.entity_label.text = [NSString stringWithFormat:@"%.0f", s.value];
            break;
        default: break;
    }
    ocd::settings_save();
}

- (void)on_button:(UIButton*)b {
    if (b.tag == BT_DUMP) {
        ocd_dump_classes();
        UIAlertController* a = [UIAlertController alertControllerWithTitle:@"Dump"
                                                                  message:@"Written to NSLog and Documents/ocd_dump.txt"
                                                           preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self.window.rootViewController presentViewController:a animated:YES completion:nil];
    } else if (b.tag == BT_RESET) {
        g_settings = Settings();
        ocd::settings_save();
        freecam::enable(false);
        self.freecam_view.hidden = YES;
        self.freecam_view.userInteractionEnabled = NO;
        [self.panel removeFromSuperview];
        self.panel = nil;
        [self toggle_panel];   // rebuild with defaults
    }
}

// ---------------------------------------------------------------------------
#pragma mark - frame tick

- (void)tick:(CADisplayLink*)link {
    static CFTimeInterval last = 0;
    CFTimeInterval now = link.timestamp;
    float dt = last > 0.0 ? (float)(now - last) : 0.016f;
    last = now;
    if (dt > 0.10f) dt = 0.10f;

    players::update();
    entities::update();
    aimbot::update(dt);
    if (freecam::enabled()) freecam::tick(dt);

    [self.esp_view refresh];
}

@end
