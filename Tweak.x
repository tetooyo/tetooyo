#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

// ---------- private classes ----------
@interface SBDockView : UIView @end
@interface SBFolderBackgroundView : UIView @end
@interface SBControlCenterContentContainerView : UIView @end
@interface SBBannerContextView : UIView @end
@interface SBLockScreenView : UIView @end
@interface _UIAlertControllerView : UIView @end
@interface SBHomeHardwareButton : NSObject @end
@interface SBLockScreenManager : NSObject
+ (id)sharedInstance;
- (BOOL)isUILocked;
@end
@interface UIApplication (P15)
- (id)_accessibilityFrontMostApplication;
@end

static BOOL pDock, pCC, pLock, pBar, pHome, pPanels, pApps;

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
    [(UIView *)ivarOf(self, "_highlightView") setHidden:YES];
    icons.transform = CGAffineTransformIdentity;
    CGRect u = CGRectNull;
    for (UIView *v in icons.subviews) {
        if (v.hidden) continue;
        [(UIView *)ivarOf(v, "_labelView") setHidden:YES];
        UIView *img = ivarOf(v, "_iconImageView") ?: v;
        u = CGRectUnion(u, [self convertRect:img.bounds fromView:img]);
    }
    if (CGRectIsNull(u)) return;
    CGFloat lift = CGRectGetMaxY(self.bounds) - 26 - CGRectGetMaxY(u);
    icons.transform = CGAffineTransformMakeTranslation(0, lift);
    bg.frame = CGRectOffset(CGRectInset(u, -16, -12), 0, lift);
    bg.layer.cornerRadius = 30;
    bg.clipsToBounds = YES;
}
%end
%end

// ---------- control center on top ----------
// The system slides the panel up from the bottom; mirror that position to the top edge
static void p15Mirror(UIView *v) {
    CGFloat H = v.superview.bounds.size.height;
    if (H > 0) v.transform = CGAffineTransformMakeTranslation(0, H - 2 * v.center.y);
}

%group CC
%hook SBControlCenterContentContainerView
- (void)setFrame:(CGRect)frame {
    self.transform = CGAffineTransformIdentity;
    %orig;
    p15Mirror(self);
}
- (void)setCenter:(CGPoint)center {
    %orig;
    p15Mirror(self);
}
- (void)layoutSubviews {
    %orig;
    p15Mirror(self);
    CAShapeLayer *m = [CAShapeLayer layer];
    m.path = [UIBezierPath bezierPathWithRoundedRect:self.bounds byRoundingCorners:UIRectCornerBottomLeft | UIRectCornerBottomRight cornerRadii:CGSizeMake(32, 32)].CGPath;
    self.layer.mask = m;
}
%end
%end

// ---------- lock screen: no swipe to unlock ----------
%group Lock
%hook SBLockScreenView
- (void)layoutSubviews {
    %orig;
    UIScrollView *s = ivarOf(self, "_foregroundScrollView");
    s.panGestureRecognizer.enabled = NO;
    [(UIView *)ivarOf(self, "_slideToUnlockView") setHidden:YES];
}
%end
%end

// ---------- hardware Home button does not close apps ----------
%group Home
%hook SBHomeHardwareButton
- (void)singlePressUp:(id)arg {
    BOOL locked = [[%c(SBLockScreenManager) sharedInstance] isUILocked];
    if (!locked && [[UIApplication sharedApplication] _accessibilityFrontMostApplication]) return;
    %orig;
}
%end
%end

// ---------- home indicator inside apps ----------
%group Bar
%hook UIWindow
- (void)layoutSubviews {
    %orig;
    if (self.windowLevel != UIWindowLevelNormal) return;
    CGSize size = self.bounds.size;
    if (size.height < [UIScreen mainScreen].bounds.size.height - 1) return;
    static char key;
    UIView *bar = objc_getAssociatedObject(self, &key);
    if (!bar) {
        bar = [UIView new];
        bar.userInteractionEnabled = NO;
        bar.backgroundColor = [UIColor whiteColor];
        bar.layer.cornerRadius = 2.5;
        bar.layer.shadowOpacity = 0.45;
        bar.layer.shadowRadius = 2;
        bar.layer.shadowOffset = CGSizeZero;
        bar.layer.zPosition = 10000;
        objc_setAssociatedObject(self, &key, bar, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self addSubview:bar];
    }
    bar.frame = CGRectMake((size.width - 300) / 2, size.height - 11, 300, 5);
}
%end
%end

// ---------- panels ----------
%group Panels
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
        pDock = flag(d, @"dock"); pCC = flag(d, @"cc"); pLock = flag(d, @"lock"); pBar = flag(d, @"bar");
        pHome = flag(d, @"home"); pPanels = flag(d, @"panels"); pApps = flag(d, @"apps");
        NSString *bid = [NSBundle mainBundle].bundleIdentifier;
        BOOL sb = [bid isEqualToString:@"com.apple.springboard"];
        if (sb && pDock) { %init(Dock); }
        if (sb && pCC) { %init(CC); }
        if (sb && pLock) { %init(Lock); }
        if (sb && pHome) { %init(Home); }
        if (sb && pPanels) { %init(Panels); }
        if (!sb && pBar) { %init(Bar); }
        if (pApps) { %init(Apps); }
    }
}
