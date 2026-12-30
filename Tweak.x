#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

// ---------- private classes ----------
@interface SBDockView : UIView @end
@interface SBRootIconListView : UIView @end
@interface SBRootFolderController : UIViewController
- (id)iconListViewAtIndex:(NSUInteger)index;
@end
@interface SBFolderBackgroundView : UIView @end
@interface SBControlCenterContentContainerView : UIView @end
@interface SBBannerContextView : UIView @end
@interface SBStatusBarStateAggregator : NSObject
- (void)_updateTimeItems;
@end
@interface UIStatusBarForegroundView : UIView @end
@interface _UIAlertControllerView : UIView @end

static BOOL pDock, pWidgets, pStatus, pPanels, pApps;

// Returns nil instead of crashing if the ivar does not exist
static id ivarOf(id obj, const char *name) {
    Ivar iv = class_getInstanceVariable(object_getClass(obj), name);
    return iv ? object_getIvar(obj, iv) : nil;
}

// ---------- widgets ----------
@interface P15Widgets : UIView {
    UILabel *_time, *_date, *_batt;
    NSTimer *_timer;
}
@end

@implementation P15Widgets
- (UILabel *)cardAt:(int)i size:(CGFloat)size color:(UIColor *)color {
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(i * 196, 0, 180, 100)];
    card.backgroundColor = color;
    card.layer.cornerRadius = 22;
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectInset(card.bounds, 12, 8)];
    l.textColor = [UIColor whiteColor];
    l.textAlignment = NSTextAlignmentCenter;
    l.numberOfLines = 2;
    l.font = [UIFont systemFontOfSize:size weight:UIFontWeightMedium];
    [card addSubview:l];
    [self addSubview:card];
    return l;
}
- (instancetype)init {
    if ((self = [super initWithFrame:CGRectMake(0, 0, 572, 100)])) {
        self.userInteractionEnabled = NO;
        _time = [self cardAt:0 size:46 color:[UIColor colorWithWhite:0 alpha:0.45]];
        _date = [self cardAt:1 size:24 color:[UIColor colorWithRed:0.95 green:0.26 blue:0.21 alpha:0.85]];
        _batt = [self cardAt:2 size:24 color:[UIColor colorWithRed:0.20 green:0.70 blue:0.35 alpha:0.85]];
        [UIDevice currentDevice].batteryMonitoringEnabled = YES;
    }
    return self;
}
- (void)tick {
    NSDateFormatter *f = [NSDateFormatter new];
    [f setDateFormat:@"HH:mm"];
    _time.text = [f stringFromDate:[NSDate date]];
    [f setDateFormat:@"EEEE\nd MMMM"];
    _date.text = [f stringFromDate:[NSDate date]];
    float b = [UIDevice currentDevice].batteryLevel;
    _batt.text = b < 0 ? @"iPad" : [NSString stringWithFormat:@"iPad\n%d%%", (int)(b * 100 + 0.5f)];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_timer invalidate];
    _timer = nil;
    if (self.window) {
        [self tick];
        _timer = [NSTimer scheduledTimerWithTimeInterval:10 target:self selector:@selector(tick) userInfo:nil repeats:YES];
    }
}
@end

// ---------- SpringBoard: dock ----------
%group Dock
%hook SBDockView
- (void)layoutSubviews {
    %orig;
    UIView *bg = ivarOf(self, "_backgroundView");
    UIView *icons = ivarOf(self, "_iconListView");
    if (!bg || !icons || !icons.subviews.count) return;
    CGRect u = CGRectNull;
    for (UIView *v in icons.subviews)
        if (!v.hidden) u = CGRectUnion(u, [self convertRect:v.frame fromView:icons]);
    if (CGRectIsNull(u)) return;
    CGRect f = CGRectIntersection(CGRectInset(u, -20, -8), self.bounds);
    bg.frame = f;
    bg.layer.cornerRadius = 30;
    bg.clipsToBounds = YES;
}
%end
%end

// ---------- SpringBoard: widgets ----------
%group Widgets
%hook SBRootIconListView
- (CGFloat)topIconInset {
    return %orig + 110;
}
%end

%hook SBRootFolderController
- (void)viewDidLayoutSubviews {
    %orig;
    if (![self respondsToSelector:@selector(iconListViewAtIndex:)]) return;
    UIView *page = [self iconListViewAtIndex:0];
    if (!page) return;
    static char key;
    P15Widgets *w = objc_getAssociatedObject(self, &key);
    if (!w) {
        w = [P15Widgets new];
        objc_setAssociatedObject(self, &key, w, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (w.superview != page) [page addSubview:w];
    w.center = CGPointMake(CGRectGetMidX(page.bounds), 80);
}
%end
%end

// ---------- status bar ----------
%group Status
%hook SBStatusBarStateAggregator
- (void)_resetTimeItemFormatter {
    %orig;
    NSDateFormatter *f = ivarOf(self, "_timeItemDateFormatter");
    [f setDateFormat:@"HH:mm  EEE d MMM"];
}
%end

%hook UIStatusBarForegroundView
- (void)layoutSubviews {
    %orig;
    UIView *time = nil, *wifi = nil, *batt = nil, *service = nil, *pct = nil;
    for (UIView *v in self.subviews) {
        NSString *c = NSStringFromClass([v class]);
        if ([c isEqualToString:@"UIStatusBarTimeItemView"]) time = v;
        else if ([c isEqualToString:@"UIStatusBarDataNetworkItemView"]) wifi = v;
        else if ([c isEqualToString:@"UIStatusBarBatteryItemView"]) batt = v;
        else if ([c isEqualToString:@"UIStatusBarBatteryPercentItemView"]) pct = v;
        else if ([c isEqualToString:@"UIStatusBarServiceItemView"]) service = v;
    }
    if (!time) return;
    CGRect f = time.frame;
    f.origin.x = 10;
    time.frame = f;
    service.hidden = YES;
    UIView *anchor = pct ?: batt;
    if (wifi && anchor) {
        CGRect w = wifi.frame;
        w.origin.x = CGRectGetMinX(anchor.frame) - w.size.width - 6;
        wifi.frame = w;
    }
}
%end
%end

// ---------- panels ----------
%group Panels
%hook SBControlCenterContentContainerView
- (void)layoutSubviews {
    %orig;
    self.layer.cornerRadius = 32;
    self.clipsToBounds = YES;
}
%end
%hook SBFolderBackgroundView
- (void)layoutSubviews {
    %orig;
    self.layer.cornerRadius = 38;
    self.clipsToBounds = YES;
}
%end
%hook SBBannerContextView
- (void)layoutSubviews {
    %orig;
    self.layer.cornerRadius = 20;
    self.clipsToBounds = YES;
    self.transform = CGAffineTransformMakeTranslation(0, 10);
}
%end
%end

// ---------- apps ----------
static UITableView *tableOf(UIView *v) {
    for (UIView *s = v.superview; s; s = s.superview)
        if ([s isKindOfClass:[UITableView class]]) return (UITableView *)s;
    return nil;
}

%group Apps
%hook UITableViewCell
- (void)setFrame:(CGRect)frame {
    UITableView *t = tableOf(self);
    if (t && t.style == UITableViewStyleGrouped && frame.size.width > 500) {
        frame.origin.x = 20;
        frame.size.width = t.bounds.size.width - 40;
    }
    %orig(frame);
}
- (void)layoutSubviews {
    %orig;
    UITableView *t = tableOf(self);
    if (!t || t.style != UITableViewStyleGrouped) return;
    NSIndexPath *p = [t indexPathForCell:self];
    if (!p) return;
    UIRectCorner c = 0;
    if (p.row == 0) c |= UIRectCornerTopLeft | UIRectCornerTopRight;
    if (p.row == [t numberOfRowsInSection:p.section] - 1) c |= UIRectCornerBottomLeft | UIRectCornerBottomRight;
    if (!c) { self.layer.mask = nil; return; }
    CAShapeLayer *m = [CAShapeLayer layer];
    m.path = [UIBezierPath bezierPathWithRoundedRect:self.bounds byRoundingCorners:c cornerRadii:CGSizeMake(10, 10)].CGPath;
    self.layer.mask = m;
}
%end
%hook _UIAlertControllerView
- (void)layoutSubviews {
    %orig;
    for (UIView *v in self.subviews) {
        v.layer.cornerRadius = 16;
        v.clipsToBounds = YES;
    }
}
%end
%end

static BOOL flag(NSDictionary *d, NSString *k) {
    return d[k] ? [d[k] boolValue] : YES;
}

%ctor {
    @autoreleasepool {
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.local.pad15.plist"];
        if (!flag(d, @"enabled")) return;
        pDock = flag(d, @"dock"); pWidgets = flag(d, @"widgets"); pStatus = flag(d, @"statusbar");
        pPanels = flag(d, @"panels"); pApps = flag(d, @"apps");
        NSString *bid = [NSBundle mainBundle].bundleIdentifier;
        BOOL sb = [bid isEqualToString:@"com.apple.springboard"];
        if (sb && pDock) { %init(Dock); }
        if (sb && pWidgets) { %init(Widgets); }
        if (sb && pPanels) { %init(Panels); }
        if (pStatus) { %init(Status); }
        if (pApps) { %init(Apps); }
    }
}
