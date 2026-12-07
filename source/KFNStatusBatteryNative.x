#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#import <math.h>

// KFN beta7: Replace the actual UIKit status-bar battery item, rather
// than drawing a floating SpringBoard widget over existing status icons.
// The only UIKit hook in this file is _UIBatteryView. The replacement
// is attached to its containing StatusBar view (not to the hidden battery).
static CFStringRef const KFNBatteryDomain=CFSTR("com.roboa.ios26spoofer");
static CFStringRef const KFNBatteryNotice=CFSTR("com.roboa.ios26spoofer/preferences.changed");
static const void *KFNBatteryRingKey=&KFNBatteryRingKey;
static const void *KFNBatteryAlphaKey=&KFNBatteryAlphaKey;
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
    double size=20;
    if (value) {
        if (CFGetTypeID(value)==CFNumberGetTypeID()) {
            CFNumberGetValue((CFNumberRef)value,kCFNumberDoubleType,&size);
        } else if (CFGetTypeID(value)==CFStringGetTypeID()) {
            size=CFStringGetDoubleValue((CFStringRef)value);
        }
        CFRelease(value);
    }
    if (!isfinite(size)) size=20;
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
        [self.layer addSublayer:_track];
        _arc=[CAShapeLayer layer];
        _arc.strokeColor=[UIColor whiteColor].CGColor;
        _arc.fillColor=[UIColor clearColor].CGColor;
        _arc.lineCap=kCALineCapRound;
        _arc.shadowOffset=CGSizeZero;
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
    CGFloat stroke=MAX(1.65,dim*.095);
    CGFloat radius=dim*.5-stroke*.6;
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
    CGFloat fontSize=charging?MAX(6.4,dim*.30):MAX(6.8,dim*.34);
    self.percent.font=[UIFont monospacedDigitSystemFontOfSize:fontSize
                                                      weight:UIFontWeightBold];
    self.percent.frame=charging ? CGRectMake(1,dim*.48,w-2,dim*.30)
                                : CGRectMake(1,dim*.28,w-2,dim*.44);
    self.bolt.frame=CGRectMake((w-dim*.26)*.5,dim*.10,dim*.26,dim*.29);
}
- (void)updateBattery {
    UIDevice *device=[UIDevice currentDevice];
    float level=device.batteryLevel;
    BOOL charging=(device.batteryState==UIDeviceBatteryStateCharging ||
                   device.batteryState==UIDeviceBatteryStateFull);
    UIColor *color=charging?[UIColor colorWithRed:.13 green:1 blue:.29 alpha:1]:
                              [UIColor whiteColor];
    self.arc.strokeColor=color.CGColor;
    self.arc.strokeEnd=level<0?0:MAX(0,MIN(1,level));
    self.arc.shadowColor=color.CGColor;
    self.arc.shadowOpacity=charging?.65:0;
    self.arc.shadowRadius=charging?4:0;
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

static BOOL KFNIsStatusBarBattery(UIView *battery,UIView **hostOut) {
    // Don't replace Control Center tiles or Battery widgets.
    // The native UIStatusBar battery item has a StatusBar ancestor.
    UIView *candidate=nil;
    for (UIView *view=battery.superview;view;view=view.superview) {
        NSString *name=NSStringFromClass([view class]);
        if ([name rangeOfString:@"StatusBar" options:NSCaseInsensitiveSearch].location!=NSNotFound) {
            if (!candidate) candidate=view;
            if ([name rangeOfString:@"Battery" options:NSCaseInsensitiveSearch].location!=NSNotFound) {
                candidate=view;
                break;
            }
        }
    }
    if (hostOut) *hostOut=candidate;
    return candidate!=nil && battery.window!=nil;
}
static void KFNUpdateNativeBattery(UIView *battery) {
    if (!battery) return;
    KFNNativeBatteryCircle *ring=objc_getAssociatedObject(battery,KFNBatteryRingKey);
    UIView *host=nil;
    BOOL useNative=KFNBatteryNativeEnabled() && KFNIsStatusBarBattery(battery,&host);
    if (!useNative) {
        [ring removeFromSuperview];
        objc_setAssociatedObject(battery,KFNBatteryRingKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        NSNumber *original=objc_getAssociatedObject(battery,KFNBatteryAlphaKey);
        if (original) {
            battery.alpha=original.doubleValue;
            objc_setAssociatedObject(battery,KFNBatteryAlphaKey,nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    if (!ring) {
        ring=[[KFNNativeBatteryCircle alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(battery,KFNBatteryRingKey,ring,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (ring.superview!=host) {
        [ring removeFromSuperview];
        [host addSubview:ring];
    }
    // The ring follows the actual Apple battery icon coordinates in all
    // UIKit apps; no hard-coded screen X/Y and no overlap with Wi-Fi.
    CGRect native=[battery convertRect:battery.bounds toView:host];
    CGFloat size=KFNBatteryCircleSize();
    CGFloat x=CGRectGetMidX(native)-size*.5;
    CGFloat y=CGRectGetMidY(native)-size*.5;
    CGRect desired=CGRectMake(x,y,size,size);
    if (!CGRectEqualToRect(desired,ring.frame)) ring.frame=desired;
    [host bringSubviewToFront:ring];
    [ring updateBattery];
    if (!objc_getAssociatedObject(battery,KFNBatteryAlphaKey))
        objc_setAssociatedObject(battery,KFNBatteryAlphaKey,@(battery.alpha),
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (battery.alpha>0) battery.alpha=0;
}
static void KFNRefreshAllBatteries(CFNotificationCenterRef center,void *observer,
                                    CFStringRef name,const void *obj,CFDictionaryRef userInfo) {
    (void)center;(void)observer;(void)name;(void)obj;(void)userInfo;
    dispatch_async(dispatch_get_main_queue(), ^{
        for (UIView *v in [KFNBatteryInstances allObjects])
            KFNUpdateNativeBattery(v);
    });
}
%group KFNRealBatteryGroup
%hook _UIBatteryView
- (void)layoutSubviews {
    %orig;
    KFNUpdateNativeBattery((UIView *)self);
}
- (void)didMoveToWindow {
    %orig;
    if (!KFNBatteryInstances) KFNBatteryInstances=[NSHashTable weakObjectsHashTable];
    [KFNBatteryInstances addObject:(UIView *)self];
    KFNUpdateNativeBattery((UIView *)self);
}
%end
%end
%ctor {
    @autoreleasepool {
        // The UIKit bundle filter loads in the status-bar owner process,
        // including SpringBoard and individual apps.
        if (!NSClassFromString(@"_UIBatteryView")) return;
        KFNBatteryInstances=[NSHashTable weakObjectsHashTable];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
            NULL,KFNRefreshAllBatteries,KFNBatteryNotice,NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately);
        %init(KFNRealBatteryGroup);
    }
}
