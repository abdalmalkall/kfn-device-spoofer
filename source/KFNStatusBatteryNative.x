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
static const void *KFNBatteryWindowRingKey=&KFNBatteryWindowRingKey;
static NSHashTable *KFNBatteryInstances;
static NSHashTable *KFNBatteryWindows;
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
static BOOL KFNStatusBarBattery(UIView *battery,UIWindow **windowOut) {
    UIWindow *window=battery.window;
    if (!window) return NO;
    BOOL statusBar=NO;
    for (UIView *view=battery;view;view=view.superview) {
        NSString *name=NSStringFromClass([view class]);
        if ([name rangeOfString:@"StatusBar"
                         options:NSCaseInsensitiveSearch].location!=NSNotFound) {
            statusBar=YES;
            break;
        }
        if (view==window) break;
    }
    if (windowOut) *windowOut=window;
    return statusBar;
}
static BOOL KFNContainsModernBattery(UIView *view,NSUInteger depth) {
    if (!view || depth>5) return NO;
    Class modern=NSClassFromString(@"_UIBatteryView");
    if (modern && [view isKindOfClass:modern]) return YES;
    for (UIView *child in view.subviews) {
        if (KFNContainsModernBattery(child,depth+1)) return YES;
    }
    return NO;
}
static BOOL KFNValidBatteryFrame(UIView *battery,UIWindow *window,CGRect *outRect) {
    if (!battery || !window) return NO;
    CGRect rect=[battery convertRect:battery.bounds toView:window];
    CGFloat w=CGRectGetWidth(window.bounds),h=CGRectGetHeight(window.bounds);
    if (!isfinite(rect.origin.x)||!isfinite(rect.origin.y)||
        !isfinite(rect.size.width)||!isfinite(rect.size.height)) return NO;
    // Reject temporarily collapsed or offscreen frames generated by the
    // transition animation. Keep the last GOOD frame on the window.
    if (rect.size.width<9||rect.size.height<8||rect.size.width>65||
        rect.size.height>65||w<120||h<16) return NO;
    CGPoint c=CGPointMake(CGRectGetMidX(rect),CGRectGetMidY(rect));
    // UIKit apps can place the status bar in a 20–60pt UIWindow.
    // The old h<150 guard rejected these windows, showing Apple's icon.
    // Fullscreen windows use a top-region guard; short windows may use
    // their entire height. All positions are relative to that window.
    CGFloat maxY=h<=130 ? h-1 : MIN(100,h*.24);
    if (c.x<3||c.x>w-3||c.y<1||c.y>maxY) return NO;
    if (outRect) *outRect=rect;
    return YES;
}
static KFNNativeBatteryCircle *KFNWindowRing(UIWindow *window,BOOL create) {
    if (!window) return nil;
    KFNNativeBatteryCircle *ring=objc_getAssociatedObject(window,KFNBatteryWindowRingKey);
    if (!ring && create) {
        ring=[[KFNNativeBatteryCircle alloc] initWithFrame:CGRectMake(0,0,22,22)];
        objc_setAssociatedObject(window,KFNBatteryWindowRingKey,ring,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [window addSubview:ring];
        if (!KFNBatteryWindows) KFNBatteryWindows=[NSHashTable weakObjectsHashTable];
        [KFNBatteryWindows addObject:window];
    }
    return ring;
}
static void KFNRestoreOriginalBattery(UIView *battery) {
    if (!battery) return;
    NSNumber *alpha=objc_getAssociatedObject(battery,KFNBatteryAlphaKey);
    // Clear the override first so setAlpha: is allowed through.
    objc_setAssociatedObject(battery,KFNBatteryAlphaKey,nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (alpha) battery.alpha=MAX(.01,alpha.doubleValue);
}
static void KFNRefreshBatteryUI(UIView *battery) {
    if (!battery) return;
    UIWindow *window=nil;
    BOOL eligible=KFNStatusBarBattery(battery,&window);
    BOOL enabled=KFNBatteryNativeEnabled();
    if (!enabled) {
        KFNRestoreOriginalBattery(battery);
        return;
    }
    if (!eligible) {
        // Old battery item detached during charging; DON'T remove the
        // replacement from the still-live UIWindow.
        return;
    }
    CGRect native;
    if (!KFNValidBatteryFrame(battery,window,&native)) {
        // Preserve the last good position through an app transition.
        KFNNativeBatteryCircle *existing=KFNWindowRing(window,NO);
        if (existing) [existing updateBattery];
        return;
    }
    KFNNativeBatteryCircle *ring=KFNWindowRing(window,YES);
    if (!ring) return;
    CGFloat size=KFNBatteryCircleSize();
    CGRect frame=CGRectMake(CGRectGetMidX(native)-size*.5,
                            CGRectGetMidY(native)-size*.5,size,size);
    // Avoid flickering due to UIKit animations and implicit layer actions.
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!CGRectEqualToRect(ring.frame,frame)) ring.frame=frame;
    if (ring.superview!=window) {
        [ring removeFromSuperview];
        [window addSubview:ring];
    }
    [window bringSubviewToFront:ring];
    ring.hidden=NO;
    [ring updateBattery];
    [CATransaction commit];
    if (!objc_getAssociatedObject(battery,KFNBatteryAlphaKey))
        objc_setAssociatedObject(battery,KFNBatteryAlphaKey,
                                 @(battery.alpha>0?battery.alpha:1),
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // Hide ONLY Apple's icon; the window-owned ring stays visible.
    if (battery.alpha>0) battery.alpha=0;
}

static void KFNRefreshAllWindowRings(void) {
    BOOL enabled=KFNBatteryNativeEnabled();
    // Refresh window-owned circles independently of transient UIKit views.
    for (UIWindow *window in [KFNBatteryWindows allObjects]) {
        KFNNativeBatteryCircle *ring=KFNWindowRing(window,NO);
        if (!ring) continue;
        if (!enabled) {
            [ring removeFromSuperview];
            objc_setAssociatedObject(window,KFNBatteryWindowRingKey,nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else {
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            [ring updateBattery];
            [CATransaction commit];
        }
    }
    if (!enabled) [KFNBatteryWindows removeAllObjects];
    for (UIView *battery in [KFNBatteryInstances allObjects])
        KFNRefreshBatteryUI(battery);
}

@interface KFNBatteryChargeCoordinator : NSObject
+ (instancetype)shared;
- (void)stateChanged:(NSNotification *)notice;
@end
@implementation KFNBatteryChargeCoordinator
+ (instancetype)shared {
    static KFNBatteryChargeCoordinator *shared;
    static dispatch_once_t once;
    dispatch_once(&once,^{shared=[KFNBatteryChargeCoordinator new];});
    return shared;
}
- (void)stateChanged:(NSNotification *)notice {
    (void)notice;
    KFNRefreshAllWindowRings();
    // Re-anchor only after UIKit finishes its charging presentation.
    for (NSNumber *delay in @[@0.2,@0.65]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(delay.doubleValue*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
            KFNRefreshAllWindowRings();
        });
    }
}
@end
static void KFNPreferencesChanged(CFNotificationCenterRef center,void *observer,
                                   CFStringRef name,const void *object,
                                   CFDictionaryRef info) {
    (void)center;(void)observer;(void)name;(void)object;(void)info;
    dispatch_async(dispatch_get_main_queue(),^{KFNRefreshAllWindowRings();});
}

%group KFNBatteryUIKitGroup
%hook _UIBatteryView
- (void)layoutSubviews {
    %orig;
    KFNRefreshBatteryUI((UIView *)self);
}
- (void)didMoveToWindow {
    %orig;
    if (!KFNBatteryInstances) KFNBatteryInstances=[NSHashTable weakObjectsHashTable];
    [KFNBatteryInstances addObject:(UIView *)self];
    KFNRefreshBatteryUI((UIView *)self);
}
- (void)setAlpha:(CGFloat)value {
    UIWindow *window=nil;
    BOOL statusBar=KFNStatusBarBattery((UIView *)self,&window);
    // Prevent the stock icon from flashing during an Apple charging animation
    // only if a working replacement is already attached to the window.
    if (statusBar && KFNBatteryNativeEnabled() &&
        KFNWindowRing(window,NO)!=nil) {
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

%group KFNLegacyStatusBatteryGroup
// Older UIKit status bars in some apps use this item directly, without
// _UIBatteryView. Do not process a legacy parent containing a modern child.
%hook UIStatusBarBatteryItemView
- (void)layoutSubviews {
    %orig;
    if (!KFNContainsModernBattery((UIView *)self,0))
        KFNRefreshBatteryUI((UIView *)self);
}
- (void)didMoveToWindow {
    %orig;
    if (!KFNBatteryInstances) KFNBatteryInstances=[NSHashTable weakObjectsHashTable];
    [KFNBatteryInstances addObject:(UIView *)self];
    if (!KFNContainsModernBattery((UIView *)self,0))
        KFNRefreshBatteryUI((UIView *)self);
}
- (void)setAlpha:(CGFloat)value {
    UIWindow *window=nil;
    if (!KFNContainsModernBattery((UIView *)self,0) &&
        KFNStatusBarBattery((UIView *)self,&window) &&
        KFNBatteryNativeEnabled() && KFNWindowRing(window,NO)!=nil) {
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
        if (!NSClassFromString(@"_UIBatteryView") &&
            !NSClassFromString(@"UIStatusBarBatteryItemView")) return;
        KFNBatteryInstances=[NSHashTable weakObjectsHashTable];
        KFNBatteryWindows=[NSHashTable weakObjectsHashTable];
        [UIDevice currentDevice].batteryMonitoringEnabled=YES;
        NSNotificationCenter *center=[NSNotificationCenter defaultCenter];
        [center addObserver:[KFNBatteryChargeCoordinator shared]
                  selector:@selector(stateChanged:)
                      name:UIDeviceBatteryStateDidChangeNotification object:nil];
        [center addObserver:[KFNBatteryChargeCoordinator shared]
                  selector:@selector(stateChanged:)
                      name:UIDeviceBatteryLevelDidChangeNotification object:nil];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                   NULL,KFNPreferencesChanged,KFNBatteryNotice,NULL,
                   CFNotificationSuspensionBehaviorDeliverImmediately);
        if (NSClassFromString(@"_UIBatteryView"))
            %init(KFNBatteryUIKitGroup);
        if (NSClassFromString(@"UIStatusBarBatteryItemView"))
            %init(KFNLegacyStatusBatteryGroup);
    }
}
