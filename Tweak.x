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

@interface SBIconView : UIView
- (id)icon;
@end
@interface NSObject (P15)
- (NSString *)applicationBundleID;
- (NSString *)bundleIdentifier;
@end
@interface UIImage (P15)
+ (UIImage *)_applicationIconImageForBundleIdentifier:(NSString *)bid format:(int)format scale:(CGFloat)scale;
@end
@interface UIApplication (P15Launch)
- (BOOL)launchApplicationWithIdentifier:(NSString *)bid suspended:(BOOL)suspended;
@end
@interface SBDockIconListView : UIView @end

@interface P15Recent : UIButton
@property (nonatomic, copy) NSString *bundleID;
@end
@implementation P15Recent
- (void)launch {
    [[UIApplication sharedApplication] launchApplicationWithIdentifier:self.bundleID suspended:NO];
}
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

// ---------- SpringBoard: iPadOS 15 dock ----------
#define P15_ICON 64.0
#define P15_GAP 16.0
#define P15_PAD 12.0

static NSMutableArray *p15Recents;   // newest first
static __weak UIView *p15Dock;

static UIView *p15Subview(UIView *dock, NSInteger tag, UIView *(^make)(void)) {
    UIView *v = [dock viewWithTag:tag];
    if (!v) { v = make(); v.tag = tag; [dock addSubview:v]; }
    return v;
}

static void p15LayoutDock(UIView *dock) {
    UIView *list = ivarOf(dock, "_iconListView");
    if (!list || dock.bounds.size.width <= 0) return;
    [(UIView *)ivarOf(dock, "_backgroundView") setHidden:YES];
    [(UIView *)ivarOf(dock, "_highlightView") setHidden:YES];
    list.transform = CGAffineTransformIdentity;
    list.frame = dock.bounds;

    NSMutableArray *icons = [NSMutableArray array];
    NSMutableSet *docked = [NSMutableSet set];
    for (UIView *v in list.subviews) {
        if (v.hidden || ![v isKindOfClass:%c(SBIconView)]) continue;
        [icons addObject:v];
        id icon = [(SBIconView *)v icon];
        if ([icon respondsToSelector:@selector(applicationBundleID)] && [icon applicationBundleID])
            [docked addObject:[icon applicationBundleID]];
    }
    [icons sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        return a.center.x < b.center.x ? NSOrderedAscending : NSOrderedDescending;
    }];

    NSMutableArray *recents = [NSMutableArray array];
    for (NSString *bid in p15Recents) {
        if (![docked containsObject:bid]) [recents addObject:bid];
        if (recents.count == 3) break;
    }

    NSUInteger total = icons.count + recents.count;
    UIView *blur = p15Subview(dock, 1500, ^UIView *{
        UIVisualEffectView *e = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleLight]];
        e.layer.cornerRadius = 28;
        e.clipsToBounds = YES;
        e.userInteractionEnabled = NO;
        return e;
    });
    [dock insertSubview:blur atIndex:0];
    UIView *line = p15Subview(dock, 1501, ^UIView *{
        UIView *l = [UIView new];
        l.backgroundColor = [UIColor colorWithWhite:0 alpha:0.25];
        return l;
    });
    for (int k = 0; k < 3; k++) [[dock viewWithTag:1600 + k] removeFromSuperview];
    blur.hidden = total == 0;
    line.hidden = !recents.count || !icons.count;
    if (!total) return;

    CGFloat extra = line.hidden ? 0 : P15_GAP + 1;
    CGFloat width = total * P15_ICON + (total - 1) * P15_GAP + extra + 2 * P15_PAD;
    CGFloat scale = MIN(1.0, (dock.bounds.size.width - 24) / width);
    CGFloat size = P15_ICON * scale, gap = P15_GAP * scale, pad = P15_PAD * scale;
    width *= scale;
    CGFloat height = size + 2 * pad;
    CGFloat left = (dock.bounds.size.width - width) / 2;
    CGFloat cy = dock.bounds.size.height - 14 - height / 2;
    blur.frame = CGRectMake(left, cy - height / 2, width, height);

    CGFloat x = left + pad + size / 2;
    for (UIView *v in icons) {
        [(UIView *)ivarOf(v, "_labelView") setHidden:YES];
        UIView *img = ivarOf(v, "_iconImageView") ?: v;
        v.transform = CGAffineTransformIdentity;
        CGFloat k = size / MAX(img.bounds.size.width, 1);
        CGPoint c = [v convertPoint:CGPointMake(CGRectGetMidX(img.bounds), CGRectGetMidY(img.bounds)) fromView:img];
        v.center = CGPointMake(x - (c.x - v.bounds.size.width / 2) * k, cy - (c.y - v.bounds.size.height / 2) * k);
        v.transform = CGAffineTransformMakeScale(k, k);
        x += size + gap;
    }
    if (!line.hidden) {
        line.frame = CGRectMake(x - size / 2, cy - size * 0.4, 1, size * 0.8);
        x += gap + 1;
    }
    NSInteger n = 0;
    for (NSString *bid in recents) {
        P15Recent *b = [P15Recent buttonWithType:UIButtonTypeCustom];
        b.tag = 1600 + n++;
        b.bundleID = bid;
        b.frame = CGRectMake(x - size / 2, cy - size / 2, size, size);
        [b setImage:[UIImage _applicationIconImageForBundleIdentifier:bid format:2 scale:[UIScreen mainScreen].scale] forState:UIControlStateNormal];
        b.imageView.contentMode = UIViewContentModeScaleAspectFit;
        b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentFill;
        b.contentVerticalAlignment = UIControlContentVerticalAlignmentFill;
        [b addTarget:b action:@selector(launch) forControlEvents:UIControlEventTouchUpInside];
        [dock addSubview:b];
        x += size + gap;
    }
}

%group Dock
%hook SBDockView
- (void)layoutSubviews {
    %orig;
    p15Dock = self;
    p15LayoutDock(self);
}
%end

%hook SBDockIconListView
+ (NSUInteger)iconColumnsForInterfaceOrientation:(NSInteger)o {
    return 10;
}
- (void)layoutIconsNow {
    %orig;
    [self.superview setNeedsLayout];
}
- (void)didAddSubview:(UIView *)v {
    %orig;
    [self.superview setNeedsLayout];
}
- (void)willRemoveSubview:(UIView *)v {
    %orig;
    [self.superview setNeedsLayout];
}
%end

%hook SpringBoard
- (void)frontDisplayDidChange:(id)display {
    %orig;
    if ([display respondsToSelector:@selector(bundleIdentifier)] && [display bundleIdentifier]) {
        NSString *bid = [display bundleIdentifier];
        [p15Recents removeObject:bid];
        [p15Recents insertObject:bid atIndex:0];
        while (p15Recents.count > 15) [p15Recents removeLastObject];
        [[NSUserDefaults standardUserDefaults] setObject:p15Recents forKey:@"Pad15Recents"];
    }
    [p15Dock setNeedsLayout];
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
        if (sb && pDock) {
            p15Recents = [([[NSUserDefaults standardUserDefaults] arrayForKey:@"Pad15Recents"] ?: @[]) mutableCopy];
            %init(Dock);
        }
        if (sb && pCC) { %init(CC); }
        if (sb && pLock) { %init(Lock); }
        if (sb && pHome) { %init(Home); }
        if (sb && pPanels) { %init(Panels); }
        if (!sb && pBar) { %init(Bar); }
        if (pApps) { %init(Apps); }
    }
}
