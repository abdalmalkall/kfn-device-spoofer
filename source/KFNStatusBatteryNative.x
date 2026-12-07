#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#import <math.h>

// Status-bar battery indicator for SpringBoard and UIKit apps.
static CFStringRef const KFNBatteryDomain=CFSTR("com.roboa.ios26spoofer");
static CFStringRef const KFNBatteryNotice=CFSTR("com.roboa.ios26spoofer/preferences.changed");
static BOOL KFNBatteryPrefs(CFStringRef key,BOOL fallback) {
    CFTypeRef value=CFPreferencesCopyAppValue(key,KFNBatteryDomain);
    if (!value) return fallback;
    BOOL state=CFGetTypeID(value)==CFBooleanGetTypeID() ?
           CFBooleanGetValue((CFBooleanRef)value):fallback;
    CFRelease(value);
    return state;
}
static BOOL KFNBatteryNativeEnabled(void) {
    return KFNBatteryPrefs(CFSTR("statusBatteryEnabled"),YES) &&
           KFNBatteryPrefs(CFSTR("statusBatteryReplaceNative"),YES);
}
static CGFloat KFNBatteryCircleSize(void) {
    CFTypeRef value=CFPreferencesCopyAppValue(CFSTR("statusBatterySize"),KFNBatteryDomain);
    double size=22;
    if (value) {
        if (CFGetTypeID(value)==CFNumberGetTypeID()) {
            CFNumberGetValue((CFNumberRef)value,kCFNumberDoubleType,&size);
        } else if (CFGetTypeID(value)==CFStringGetTypeID()) {
            size=CFStringGetDoubleValue((CFStringRef)value);
        }
        CFRelease(value);
    }
    if (!isfinite(size)) size=22;
    // Keep inside the standard status-bar battery item.
    return MAX(16,MIN(24,size));
}

@interface KFNNativeBatteryCircle : UIView
@property(nonatomic,strong) CAShapeLayer *track;
@property(nonatomic,strong) CAShapeLayer *arc;
@property(nonatomic,strong) UILabel *percent;
@property(nonatomic,strong) UIImageView *bolt;
- (void)updateBattery;
@end

@implementation KFNNativeBatteryCircle
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        self.userInteractionEnabled=NO;
        self.opaque=NO;
        self.backgroundColor=[UIColor clearColor];
        _track=[CAShapeLayer layer];
        _track.strokeColor=[UIColor colorWithWhite:1 alpha:.23].CGColor;
        _track.fillColor=[UIColor clearColor].CGColor;
        _track.lineCap=kCALineCapRound;
        _track.contentsScale=[UIScreen mainScreen].scale;
        [self.layer addSublayer:_track];
        _arc=[CAShapeLayer layer];
        _arc.strokeColor=[UIColor whiteColor].CGColor;
        _arc.fillColor=[UIColor clearColor].CGColor;
        _arc.lineCap=kCALineCapRound;
        _arc.shadowOffset=CGSizeZero;
        _arc.contentsScale=[UIScreen mainScreen].scale;
        [self.layer addSublayer:_arc];
        _percent=[[UILabel alloc] initWithFrame:CGRectZero];
        _percent.adjustsFontSizeToFitWidth=YES;
        _percent.minimumScaleFactor=.7;
        _percent.textAlignment=NSTextAlignmentCenter;
        _percent.backgroundColor=[UIColor clearColor];
        [self addSubview:_percent];
        _bolt=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"bolt.fill"]];
        _bolt.contentMode=UIViewContentModeScaleAspectFit;
        _bolt.hidden=YES;
        [self addSubview:_bolt];
        [self updateBattery];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w=CGRectGetWidth(self.bounds),h=CGRectGetHeight(self.bounds);
    CGFloat dim=MIN(w,h);
    if (dim<10) return;
    CGFloat stroke=MAX(1.45,MIN(1.90,dim*.082));
    CGFloat radius=dim*.5-stroke*.75;
    UIBezierPath *shape=[UIBezierPath bezierPathWithArcCenter:
         CGPointMake(w*.5,h*.5) radius:radius startAngle:-M_PI_2
         endAngle:M_PI*1.5 clockwise:YES];
    self.track.frame=self.bounds;
    self.track.path=shape.CGPath;
    self.track.lineWidth=stroke;
    self.arc.frame=self.bounds;
    self.arc.path=shape.CGPath;
    self.arc.lineWidth=stroke;
    BOOL charging=!self.bolt.hidden;
    // Fit 100% too, without squeezing shorter percentages.
    BOOL longLabel=self.percent.text.length>=4;
    CGFloat fontSize=charging?dim*.35:dim*.39;
    if (longLabel) fontSize*=.84;
    fontSize=MAX(6.1,MIN(9.2,fontSize));
    self.percent.font=[UIFont monospacedDigitSystemFontOfSize:fontSize
                                                      weight:UIFontWeightBold];
    self.percent.frame=charging ? CGRectMake(2,dim*.48,w-4,dim*.35)
                                : CGRectMake(2,dim*.315,w-4,dim*.38);
    self.bolt.frame=CGRectMake((w-dim*.27)*.5,dim*.12,dim*.27,dim*.28);
}
- (void)updateBattery {
    UIDevice *device=[UIDevice currentDevice];
    float level=device.batteryLevel;
    BOOL charging=(device.batteryState==UIDeviceBatteryStateCharging ||
                   device.batteryState==UIDeviceBatteryStateFull);
    UIColor *color=charging?[UIColor colorWithRed:.20 green:.98 blue:.42 alpha:1]:
                              [UIColor colorWithWhite:1 alpha:.98];
    self.track.strokeColor=(charging?
        [UIColor colorWithRed:.20 green:.98 blue:.42 alpha:.22]:
        [UIColor colorWithWhite:1 alpha:.20]).CGColor;
    self.arc.strokeColor=color.CGColor;
    self.arc.strokeEnd=level<0?0:MAX(0,MIN(1,level));
    self.arc.shadowColor=color.CGColor;
    self.arc.shadowOpacity=charging?.32:0;
    self.arc.shadowRadius=charging?2.2:0;
    self.percent.textColor=color;
    self.percent.text=level<0?@"--%":[NSString stringWithFormat:@"%.0f%%",
                                                 roundf(level*100.0f)];
    self.bolt.hidden=!charging;
    self.bolt.tintColor=color;
    self.accessibilityLabel=charging ?
        [NSString stringWithFormat:@"Battery charging, %@",self.percent.text]:
        [NSString stringWithFormat:@"Battery %@",self.percent.text];
    [self setNeedsLayout];
}
@end

// A ring belongs to the status-bar foreground that owns the battery slot.
// SpringBoard and apps can each have several bars during a transition.
static Class KFNModernGlyph, KFNLegacyGlyph, KFNModernContainer;
static Class KFNModernForeground, KFNLegacyForeground, KFNModernBar, KFNLegacyBar;
static const void *KFNBarKey=&KFNBarKey;
static const void *KFNStockKey=&KFNStockKey;
static NSHashTable<UIView *> *KFNBars;
static BOOL KFNEnabled;
static CGFloat KFNSize;

@interface KFNStockState : NSObject
@property(nonatomic,weak) UIView *owner;
@property(nonatomic) BOOL intendedHidden;
@end
@implementation KFNStockState
@end

@interface KFNBarState : NSObject
@property(nonatomic,strong) KFNNativeBatteryCircle *ring;
@property(nonatomic,weak) UIView *anchor;
@property(nonatomic,strong) NSHashTable<UIView *> *suppressed;
@property(nonatomic) BOOL refreshing;
@end
@implementation KFNBarState
@end

static BOOL KFNKind(UIView *view, Class cls) {
    return cls && [view isKindOfClass:cls];
}

static BOOL KFNIsBarHost(UIView *view) {
    return KFNKind(view,KFNModernForeground)||KFNKind(view,KFNLegacyForeground)||
           KFNKind(view,KFNModernBar)||KFNKind(view,KFNLegacyBar);
}

static UIView *KFNHost(UIView *view) {
    for (UIView *p=view.superview; p && ![p isKindOfClass:[UIWindow class]]; p=p.superview)
        if (KFNIsBarHost(p)) return p;
    return nil;
}

static BOOL KFNIsStockBattery(UIView *view) {
    return KFNKind(view,KFNModernGlyph)||KFNKind(view,KFNLegacyGlyph)||
           KFNKind(view,KFNModernContainer);
}

static BOOL KFNStockIsVisible(UIView *view, UIView *host) {
    for (UIView *p=view; p && p!=host; p=p.superview) {
        KFNStockState *mark=objc_getAssociatedObject(p,KFNStockKey);
        if ((mark ? mark.intendedHidden : p.hidden) || p.alpha<=.01) return NO;
    }
    return YES;
}

static void KFNRestoreStock(UIView *view, UIView *host) {
    KFNStockState *mark=objc_getAssociatedObject(view,KFNStockKey);
    if (!mark || (mark.owner && mark.owner!=host)) return;
    objc_setAssociatedObject(view,KFNStockKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    view.layer.hidden=mark.intendedHidden;
}

static void KFNSuppressStock(UIView *view, UIView *host, KFNBarState *state) {
    KFNStockState *mark=objc_getAssociatedObject(view,KFNStockKey);
    if (!mark || mark.owner!=host) {
        BOOL hidden=mark ? mark.intendedHidden : (view.hidden || view.layer.hidden);
        mark=[KFNStockState new];
        mark.owner=host;
        mark.intendedHidden=hidden;
        objc_setAssociatedObject(view,KFNStockKey,mark,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [state.suppressed addObject:view];
    if (!view.layer.hidden) view.layer.hidden=YES;
}

static BOOL KFNSlot(UIView *view, UIView *host, CGPoint *center) {
    CGRect r=[view convertRect:view.bounds toView:host];
    if (!isfinite(r.origin.x)||!isfinite(r.origin.y)||
        !isfinite(r.size.width)||!isfinite(r.size.height)||
        r.size.width<8||r.size.height<7||r.size.width>100||r.size.height>65) return NO;
    CGPoint mid=CGPointMake(CGRectGetMidX(r),CGRectGetMidY(r));
    if (!CGRectContainsPoint(CGRectInset(host.bounds,-2,-2),mid)) return NO;
    *center=mid;
    return YES;
}

static void KFNCollectStock(UIView *node, NSMutableArray<UIView *> *views) {
    for (UIView *sub in node.subviews) {
        if ([sub isKindOfClass:[KFNNativeBatteryCircle class]] || KFNIsBarHost(sub))
            continue;
        if (KFNIsStockBattery(sub)) [views addObject:sub];
        KFNCollectStock(sub,views);
    }
}

static void KFNClearBar(UIView *host, KFNBarState *state) {
    [state.ring removeFromSuperview];
    state.ring=nil;
    state.anchor=nil;
    for (UIView *view in state.suppressed.allObjects) KFNRestoreStock(view,host);
    [state.suppressed removeAllObjects];
}

static void KFNRefreshBar(UIView *host) {
    if (!host) return;
    KFNBarState *state=objc_getAssociatedObject(host,KFNBarKey);
    if (state.refreshing) return;
    if (!KFNEnabled || !host.window) {
        if (state) KFNClearBar(host,state);
        return;
    }
    [KFNBars addObject:host];
    if (!state) {
        state=[KFNBarState new];
        state.suppressed=[NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(host,KFNBarKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    state.refreshing=YES;

    NSMutableArray<UIView *> *stock=[NSMutableArray array];
    KFNCollectStock(host,stock);
    UIView *anchor=nil;
    CGPoint center=CGPointZero;
    CGFloat bestDistance=CGFLOAT_MAX;
    NSInteger bestKind=-1;
    UIView *previous=state.anchor;
    for (UIView *view in stock) {
        CGPoint point;
        if (!KFNStockIsVisible(view,host)||!KFNSlot(view,host,&point)) continue;
        NSInteger kind=KFNKind(view,KFNModernGlyph)?2:1;
        if (view==previous && kind==2) {
            anchor=view;
            center=point;
            break;
        }
        CGFloat distance=state.ring ? hypot(point.x-state.ring.center.x,
                                             point.y-state.ring.center.y):0;
        if (kind>bestKind || (kind==bestKind && distance<bestDistance)) {
            anchor=view;
            center=point;
            bestKind=kind;
            bestDistance=distance;
        }
    }

    [UIView performWithoutAnimation:^{
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        if (!anchor) {
            // Keep the last good geometry only while the same visible item is
            // still attached and UIKit has temporarily zeroed its frame.
            if (state.ring && previous && [stock containsObject:previous] &&
                KFNStockIsVisible(previous,host)) {
                for (UIView *view in stock) KFNSuppressStock(view,host,state);
            } else {
                KFNClearBar(host,state);
            }
        } else {
            BOOL isNew=!state.ring;
            if (isNew) state.ring=[[KFNNativeBatteryCircle alloc] initWithFrame:CGRectZero];
            if (state.ring) {
                CGFloat scale=host.window.screen.scale;
                if (scale<1) scale=1;
                CGRect frame=CGRectMake(round((center.x-KFNSize*.5)*scale)/scale,
                                        round((center.y-KFNSize*.5)*scale)/scale,
                                        KFNSize,KFNSize);
                if (!CGRectEqualToRect(state.ring.frame,frame)) state.ring.frame=frame;
                if (state.ring.superview!=host) [host addSubview:state.ring];
                else if (host.subviews.lastObject!=state.ring) [host bringSubviewToFront:state.ring];
                if (isNew) [state.ring layoutIfNeeded];
                state.anchor=anchor;
                for (UIView *view in stock) KFNSuppressStock(view,host,state);
            }
        }
        for (UIView *view in state.suppressed.allObjects) {
            if ([stock containsObject:view]) continue;
            KFNRestoreStock(view,host);
            [state.suppressed removeObject:view];
        }
        [CATransaction commit];
    }];
    state.refreshing=NO;
}

static void KFNStockChanged(UIView *view) {
    KFNStockState *mark=objc_getAssociatedObject(view,KFNStockKey);
    UIView *oldHost=mark.owner;
    UIView *host=KFNHost(view);
    if (mark && oldHost!=host) {
        KFNRestoreStock(view,oldHost);
        KFNRefreshBar(oldHost);
    }
    KFNRefreshBar(host);
}

static void KFNStockVisibilityChanged(UIView *view, BOOL hidden) {
    KFNStockState *mark=objc_getAssociatedObject(view,KFNStockKey);
    if (mark) mark.intendedHidden=hidden;
    KFNStockChanged(view);
}

static void KFNReloadBatteryPrefs(void) {
    CFPreferencesAppSynchronize(KFNBatteryDomain);
    KFNEnabled=KFNBatteryNativeEnabled();
    KFNSize=KFNBatteryCircleSize();
}

@interface KFNBatteryCoordinator : NSObject
+ (instancetype)shared;
- (void)batteryChanged:(NSNotification *)notice;
@end
@implementation KFNBatteryCoordinator
+ (instancetype)shared {
    static KFNBatteryCoordinator *observer;
    static dispatch_once_t once;
    dispatch_once(&once,^{ observer=[KFNBatteryCoordinator new]; });
    return observer;
}
- (void)batteryChanged:(NSNotification *)notice {
    (void)notice;
    dispatch_async(dispatch_get_main_queue(),^{
        for (UIView *bar in KFNBars.allObjects) {
            KFNRefreshBar(bar);
            KFNBarState *state=objc_getAssociatedObject(bar,KFNBarKey);
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            [state.ring updateBattery];
            [CATransaction commit];
        }
    });
}
@end

static void KFNPreferencesChanged(CFNotificationCenterRef center,void *observer,
                                  CFStringRef name,const void *object,CFDictionaryRef info) {
    (void)center;(void)observer;(void)name;(void)object;(void)info;
    dispatch_async(dispatch_get_main_queue(),^{
        KFNReloadBatteryPrefs();
        for (UIView *bar in KFNBars.allObjects) KFNRefreshBar(bar);
    });
}

%group KFNModernBattery
%hook _UIBatteryView
- (void)layoutSubviews { %orig; KFNStockChanged((UIView *)self); }
- (void)didMoveToSuperview { %orig; KFNStockChanged((UIView *)self); }
- (void)didMoveToWindow { %orig; KFNStockChanged((UIView *)self); }
- (void)setHidden:(BOOL)hidden {
    %orig;
    KFNStockVisibilityChanged((UIView *)self,hidden);
}
- (void)setAlpha:(CGFloat)alpha {
    UIView *view=(UIView *)self;
    BOOL wasVisible=view.alpha>.01;
    %orig;
    if (wasVisible!=(alpha>.01)) KFNStockChanged(view);
}
%end
%end

%group KFNLegacyBattery
%hook UIStatusBarBatteryItemView
- (void)layoutSubviews { %orig; KFNStockChanged((UIView *)self); }
- (void)didMoveToSuperview { %orig; KFNStockChanged((UIView *)self); }
- (void)didMoveToWindow { %orig; KFNStockChanged((UIView *)self); }
- (void)setHidden:(BOOL)hidden {
    %orig;
    KFNStockVisibilityChanged((UIView *)self,hidden);
}
- (void)setAlpha:(CGFloat)alpha {
    UIView *view=(UIView *)self;
    BOOL wasVisible=view.alpha>.01;
    %orig;
    if (wasVisible!=(alpha>.01)) KFNStockChanged(view);
}
%end
%end

%group KFNForeground
%hook _UIStatusBarForegroundView
- (void)layoutSubviews { %orig; KFNRefreshBar((UIView *)self); }
- (void)didMoveToWindow { %orig; KFNRefreshBar((UIView *)self); }
%end
%end

%ctor {
    @autoreleasepool {
        KFNModernGlyph=NSClassFromString(@"_UIBatteryView");
        KFNLegacyGlyph=NSClassFromString(@"UIStatusBarBatteryItemView");
        KFNModernContainer=NSClassFromString(@"_UIStatusBarBatteryItemView");
        KFNModernForeground=NSClassFromString(@"_UIStatusBarForegroundView");
        KFNLegacyForeground=NSClassFromString(@"UIStatusBarForegroundView");
        KFNModernBar=NSClassFromString(@"_UIStatusBar");
        KFNLegacyBar=NSClassFromString(@"UIStatusBar");
        if (!KFNModernGlyph && !KFNLegacyGlyph) return;
        KFNBars=[NSHashTable weakObjectsHashTable];
        KFNReloadBatteryPrefs();
        [UIDevice currentDevice].batteryMonitoringEnabled=YES;
        NSNotificationCenter *center=[NSNotificationCenter defaultCenter];
        KFNBatteryCoordinator *observer=[KFNBatteryCoordinator shared];
        [center addObserver:observer selector:@selector(batteryChanged:)
                       name:UIDeviceBatteryStateDidChangeNotification object:nil];
        [center addObserver:observer selector:@selector(batteryChanged:)
                       name:UIDeviceBatteryLevelDidChangeNotification object:nil];
        [center addObserver:observer selector:@selector(batteryChanged:)
                       name:UIApplicationDidBecomeActiveNotification object:nil];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                  NULL,KFNPreferencesChanged,KFNBatteryNotice,NULL,
                  CFNotificationSuspensionBehaviorDeliverImmediately);
        if (KFNModernGlyph) { %init(KFNModernBattery); }
        if (KFNLegacyGlyph) { %init(KFNLegacyBattery); }
        if (KFNModernForeground) { %init(KFNForeground); }
    }
}
