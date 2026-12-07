#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#import <math.h>

// KFN beta11: Consistent replacement in SpringBoard and inside apps.
// Modern _UIBatteryView and legacy UIStatusBarBatteryItemView both supported.
// Ring remains window-anchored through status-bar window transitions.
static CFStringRef const KFNBatteryDomain=CFSTR("com.roboa.ios26spoofer");
static CFStringRef const KFNBatteryNotice=CFSTR("com.roboa.ios26spoofer/preferences.changed");
static const void *KFNBatteryAlphaKey=&KFNBatteryAlphaKey;
static const void *KFNBatteryLayerHiddenKey=&KFNBatteryLayerHiddenKey;
static const void *KFNBatteryWindowRingKey=&KFNBatteryWindowRingKey;
static NSHashTable *KFNBatteryInstances;
static BOOL KFNBatteryPrefs(CFStringRef key,BOOL fallback) {
    CFPreferencesAppSynchronize(KFNBatteryDomain);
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
@property(nonatomic,strong) NSTimer *timer;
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
        [UIDevice currentDevice].batteryMonitoringEnabled=YES;
        NSNotificationCenter *nc=[NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(updateBattery)
                   name:UIDeviceBatteryLevelDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(updateBattery)
                   name:UIDeviceBatteryStateDidChangeNotification object:nil];
        // Some iOS apps do not post events for intermediate battery updates.
        self.timer=[NSTimer timerWithTimeInterval:30 target:self selector:@selector(updateBattery)
                                        userInfo:nil repeats:YES];
        [[NSRunLoop mainRunLoop] addTimer:self.timer forMode:NSRunLoopCommonModes];
        [self updateBattery];
    }
    return self;
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self.timer invalidate];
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

// A _UIBatteryView is disposable. iOS 16 may destroy, hide, or animate
// that view when USB charging starts. Put ONE indicator directly in the
// containing UIWindow, which survives those transient battery-view changes.
// This also avoids inheriting the native battery item's alpha/hidden state.

/*
 * KFN beta12 — one battery ring per process, not one ring per UIWindow.
 * iOS 16 can use both _UIBatteryView and UIStatusBarBatteryItemView
 * simultaneously. Drawing through both paths produced two rings, one of
 * them beneath the status bar (reported on iPhone X).
 *
 * Keep _UIBatteryView as the source of truth and the ring attached to a
 * window, so charging rebuilds cannot remove it.
 */
static KFNNativeBatteryCircle *KFNActiveBatteryRing;
static NSHashTable *KFNHiddenBatteryViews;

static BOOL KFNIsActualStatusBarBattery(UIView *battery,UIWindow **windowOut) {
    UIWindow *window=battery.window;
    if (!window || window.hidden) return NO;
    BOOL isStatusBar=NO;
    // Require a genuine status-bar ANCESTOR, not a legacy view whose
    // own name merely contains "StatusBar".
    for (UIView *view=battery.superview;view;view=view.superview) {
        NSString *name=NSStringFromClass([view class]);
        if ([name rangeOfString:@"StatusBar"
                        options:NSCaseInsensitiveSearch].location!=NSNotFound) {
            isStatusBar=YES;
            break;
        }
        if (view==window) break;
    }
    if (windowOut) *windowOut=window;
    return isStatusBar;
}
static BOOL KFNStatusBatteryRect(UIView *battery,UIWindow *window,CGRect *frame) {
    if (!battery || !window) return NO;
    CGRect r=[battery convertRect:battery.bounds toView:window];
    CGFloat w=CGRectGetWidth(window.bounds);
    CGFloat h=CGRectGetHeight(window.bounds);
    if (!isfinite(r.origin.x)||!isfinite(r.origin.y)||
        !isfinite(r.size.width)||!isfinite(r.size.height)) return NO;
    if (w<120||h<16||r.size.width<9||r.size.height<8||
        r.size.width>65||r.size.height>65) return NO;
    CGPoint middle=CGPointMake(CGRectGetMidX(r),CGRectGetMidY(r));
    // On iPhone X, the status bar is confined to the top edge.
    // Reject duplicate/legacy positions below it, including y≈110.
    CGFloat maxY=(h<=130) ? h-1 : MIN(78.0,h*.18);
    if (middle.x<3||middle.x>w-3||middle.y<1||middle.y>maxY)
        return NO;
    if (frame) *frame=r;
    return YES;
}
static UIView *KFNOriginalBatteryContainer(UIView *battery) {
    // Apple's status-bar battery parent can be private subclasses with
    // different names. Hide the battery-only wrapper including its text,
    // but never the shared container that holds Wi-Fi or cellular icons.
    for (UIView *view=battery.superview;view;view=view.superview) {
        NSString *name=NSStringFromClass([view class]);
        BOOL hasStatus=[name rangeOfString:@"StatusBar"
                      options:NSCaseInsensitiveSearch].location!=NSNotFound;
        BOOL hasBattery=[name rangeOfString:@"Battery"
                      options:NSCaseInsensitiveSearch].location!=NSNotFound;
        if (hasStatus && hasBattery) return view;
        if ([view isKindOfClass:[UIWindow class]]) break;
    }
    return battery;
}
static BOOL KFNIsReplacementVisibleForWindow(UIWindow *window) {
    return KFNActiveBatteryRing && KFNActiveBatteryRing.superview==window &&
           !KFNActiveBatteryRing.hidden && KFNBatteryNativeEnabled();
}
static void KFNRememberAndHideNative(UIView *view) {
    if (!view) return;
    if (!KFNHiddenBatteryViews) KFNHiddenBatteryViews=[NSHashTable weakObjectsHashTable];
    if (!objc_getAssociatedObject(view,KFNBatteryAlphaKey)) {
        objc_setAssociatedObject(view,KFNBatteryAlphaKey,
                                 @(view.alpha>0.01?view.alpha:1.0),
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!objc_getAssociatedObject(view,KFNBatteryLayerHiddenKey)) {
        objc_setAssociatedObject(view,KFNBatteryLayerHiddenKey,
                                 @(view.layer.hidden),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [KFNHiddenBatteryViews addObject:view];
    if (view.alpha>0.01) view.alpha=0;
    // UIKit can reapply a view alpha during charging/status-bar transitions.
    // Suppress the stock view's rendering separately from its layout.
    if (!view.layer.hidden) view.layer.hidden=YES;
}
static void KFNRestoreHiddenNative(UIView *view) {
    NSNumber *saved=objc_getAssociatedObject(view,KFNBatteryAlphaKey);
    if (!saved) return;
    // Clear the marker before setting alpha so hooks can restore it.
    objc_setAssociatedObject(view,KFNBatteryAlphaKey,nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSNumber *layerHidden=objc_getAssociatedObject(view,KFNBatteryLayerHiddenKey);
    objc_setAssociatedObject(view,KFNBatteryLayerHiddenKey,nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    view.alpha=saved.doubleValue;
    if (layerHidden) view.layer.hidden=layerHidden.boolValue;
}
static void KFNHideMatchingStockViews(UIView *view,UIWindow *window,CGRect slot) {
    if (view==KFNActiveBatteryRing) return;
    NSString *name=NSStringFromClass([view class]);
    BOOL stockBattery=[name rangeOfString:@"UIBatteryView"
                   options:NSCaseInsensitiveSearch].location!=NSNotFound ||
        ([name rangeOfString:@"StatusBar" options:NSCaseInsensitiveSearch].location!=NSNotFound &&
         [name rangeOfString:@"Battery" options:NSCaseInsensitiveSearch].location!=NSNotFound);
    CGRect frame;
    if (stockBattery && KFNStatusBatteryRect(view,window,&frame) &&
        CGRectIntersectsRect(CGRectInset(slot,-2,-2),frame) &&
        fabs(CGRectGetMidX(slot)-CGRectGetMidX(frame))<=10 &&
        fabs(CGRectGetMidY(slot)-CGRectGetMidY(frame))<=8) {
        KFNRememberAndHideNative(view);
        return;
    }
    for (UIView *child in view.subviews)
        KFNHideMatchingStockViews(child,window,slot);
}
static void KFNHideStockBatteryAtSlot(UIView *battery,UIWindow *window,CGRect slot) {
    // The charging rectangle can belong to a sibling of the battery view.
    // Anchor the scan to the status bar and the battery slot only.
    UIView *bar=nil;
    for (UIView *view=battery.superview;view && view!=window;view=view.superview) {
        if ([NSStringFromClass([view class]) rangeOfString:@"StatusBar"
                            options:NSCaseInsensitiveSearch].location!=NSNotFound)
            bar=view;
    }
    KFNRememberAndHideNative(battery);
    KFNRememberAndHideNative(KFNOriginalBatteryContainer(battery));
    if (bar) KFNHideMatchingStockViews(bar,window,slot);
}
static void KFNRefreshBattery(UIView *battery) {
    if (!battery) return;
    UIWindow *window=nil;
    BOOL eligible=KFNIsActualStatusBarBattery(battery,&window);
    if (!KFNBatteryNativeEnabled()) {
        KFNRestoreHiddenNative(battery);
        return;
    }
    if (!eligible) return;
    CGRect original;
    if (!KFNStatusBatteryRect(battery,window,&original)) {
        // During a transient layout, keep the last good ring and ensure
        // the original icon does not flash back underneath it.
        if (KFNIsReplacementVisibleForWindow(window))
            KFNHideStockBatteryAtSlot(battery,window,KFNActiveBatteryRing.frame);
        return;
    }
    if (!KFNActiveBatteryRing)
        KFNActiveBatteryRing=[[KFNNativeBatteryCircle alloc]
                                      initWithFrame:CGRectMake(0,0,22,22)];
    if (!KFNActiveBatteryRing) return;
    CGFloat size=KFNBatteryCircleSize();
    CGRect wanted=CGRectMake(CGRectGetMidX(original)-size*.5,
                             CGRectGetMidY(original)-size*.5,size,size);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (KFNActiveBatteryRing.superview!=window) {
        UIWindow *oldWindow=KFNActiveBatteryRing.window;
        [KFNActiveBatteryRing removeFromSuperview];
        if (oldWindow) {
            for (UIView *view in KFNHiddenBatteryViews.allObjects) {
                if (view.window!=oldWindow) continue;
                KFNRestoreHiddenNative(view);
                [KFNHiddenBatteryViews removeObject:view];
            }
        }
        [window addSubview:KFNActiveBatteryRing];
    }
    if (!CGRectEqualToRect(KFNActiveBatteryRing.frame,wanted))
        KFNActiveBatteryRing.frame=wanted;
    [window bringSubviewToFront:KFNActiveBatteryRing];
    KFNActiveBatteryRing.hidden=NO;
    [KFNActiveBatteryRing updateBattery];
    KFNHideStockBatteryAtSlot(battery,window,original);
    [CATransaction commit];
}
static void KFNRefreshAllBatteries(void) {
    if (!KFNBatteryNativeEnabled()) {
        [KFNActiveBatteryRing removeFromSuperview];
        KFNActiveBatteryRing=nil;
        for (UIView *v in [KFNHiddenBatteryViews allObjects])
            KFNRestoreHiddenNative(v);
        [KFNHiddenBatteryViews removeAllObjects];
        return;
    }
    [KFNActiveBatteryRing updateBattery];
    // A detached native battery during USB transitions must not discard
    // or re-position our active window-owned replacement.
    for (UIView *battery in [KFNBatteryInstances allObjects])
        KFNRefreshBattery(battery);
}
@interface KFNBatteryCoordinator : NSObject
+ (instancetype)shared;
- (void)batteryChanged:(NSNotification *)notice;
@end
@implementation KFNBatteryCoordinator
+ (instancetype)shared {
    static KFNBatteryCoordinator *coordinator;
    static dispatch_once_t once;
    dispatch_once(&once,^{ coordinator=[KFNBatteryCoordinator new]; });
    return coordinator;
}
- (void)batteryChanged:(NSNotification *)notice {
    (void)notice;
    KFNRefreshAllBatteries();
    for (NSNumber *delay in @[@0.2,@0.65]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                       (int64_t)(delay.doubleValue*NSEC_PER_SEC)),
                       dispatch_get_main_queue(),^{
            KFNRefreshAllBatteries();
        });
    }
}
@end
static void KFNPreferencesChanged(CFNotificationCenterRef center,void *observer,
                                   CFStringRef name,const void *object,
                                   CFDictionaryRef info) {
    (void)center;(void)observer;(void)name;(void)object;(void)info;
    dispatch_async(dispatch_get_main_queue(),^{ KFNRefreshAllBatteries(); });
}

%group KFNModernBatteryGroup
%hook _UIBatteryView
- (void)layoutSubviews {
    %orig;
    KFNRefreshBattery((UIView *)self);
}
- (void)didMoveToWindow {
    %orig;
    if (!KFNBatteryInstances) KFNBatteryInstances=[NSHashTable weakObjectsHashTable];
    [KFNBatteryInstances addObject:(UIView *)self];
    KFNRefreshBattery((UIView *)self);
}
- (void)setAlpha:(CGFloat)value {
    UIWindow *window=nil;
    BOOL status=KFNIsActualStatusBarBattery((UIView *)self,&window);
    UIView *container=KFNOriginalBatteryContainer((UIView *)self);
    if (container==(UIView *)self && status &&
        KFNIsReplacementVisibleForWindow(window)) {
        if (value>0.01)
            objc_setAssociatedObject(self,KFNBatteryAlphaKey,@(value),
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        %orig(0);
    } else {
        %orig(value);
    }
}
%end
%end

// Never create another KFN ring from the legacy parent class.
// It exists only to keep Apple's percent+icon container hidden.
%group KFNOriginalBatteryContainerGroup
%hook UIStatusBarBatteryItemView
- (void)layoutSubviews {
    %orig;
    if (KFNIsReplacementVisibleForWindow(((UIView *)self).window) &&
        objc_getAssociatedObject(self,KFNBatteryAlphaKey)) {
        KFNRememberAndHideNative((UIView *)self);
    }
}
- (void)setAlpha:(CGFloat)value {
    UIWindow *window=((UIView *)self).window;
    if (KFNIsReplacementVisibleForWindow(window) &&
        objc_getAssociatedObject(self,KFNBatteryAlphaKey)) {
        if (value>0.01)
            objc_setAssociatedObject(self,KFNBatteryAlphaKey,@(value),
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        %orig(0);
    } else {
        %orig(value);
    }
}
%end
%end

%ctor {
    @autoreleasepool {
        if (!NSClassFromString(@"_UIBatteryView")) return;
        KFNBatteryInstances=[NSHashTable weakObjectsHashTable];
        KFNHiddenBatteryViews=[NSHashTable weakObjectsHashTable];
        [UIDevice currentDevice].batteryMonitoringEnabled=YES;
        NSNotificationCenter *center=[NSNotificationCenter defaultCenter];
        [center addObserver:[KFNBatteryCoordinator shared]
                   selector:@selector(batteryChanged:)
                       name:UIDeviceBatteryStateDidChangeNotification object:nil];
        [center addObserver:[KFNBatteryCoordinator shared]
                   selector:@selector(batteryChanged:)
                       name:UIDeviceBatteryLevelDidChangeNotification object:nil];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                  NULL,KFNPreferencesChanged,KFNBatteryNotice,NULL,
                  CFNotificationSuspensionBehaviorDeliverImmediately);
        %init(KFNModernBatteryGroup);
        if (NSClassFromString(@"UIStatusBarBatteryItemView"))
            %init(KFNOriginalBatteryContainerGroup);
    }
}
