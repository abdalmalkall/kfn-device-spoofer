#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreFoundation/CoreFoundation.h>
#import <math.h>

// KFN 1.5 beta3: system-wide pass-through battery window in SpringBoard.
// A single SpringBoard overlay is visible on the Lock Screen, Home Screen,
// and in apps, without injecting the spoofing hooks into third-party apps.
static CFStringRef const KFNSBDomain=CFSTR("com.roboa.ios26spoofer");
static CFStringRef const KFNSBNotify=CFSTR("com.roboa.ios26spoofer/preferences.changed");

static BOOL KFNSBEnabled(void) {
    CFPreferencesAppSynchronize(KFNSBDomain);
    CFTypeRef v=CFPreferencesCopyAppValue(CFSTR("statusBatteryEnabled"),KFNSBDomain);
    if (!v) return YES;
    BOOL enabled=(CFGetTypeID(v)==CFBooleanGetTypeID()) ? CFBooleanGetValue((CFBooleanRef)v) : YES;
    CFRelease(v);
    return enabled;
}

@interface KFNGlobalRing : UIView
@property(nonatomic,strong) CAShapeLayer *track;
@property(nonatomic,strong) CAShapeLayer *progress;
@property(nonatomic,strong) UILabel *number;
@property(nonatomic,strong) UIImageView *bolt;
- (void)showLevel:(float)level charging:(BOOL)charging;
@end

@implementation KFNGlobalRing
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        self.userInteractionEnabled=NO;
        self.opaque=NO;
        self.backgroundColor=[UIColor colorWithWhite:.045 alpha:.88];
        self.layer.cornerRadius=CGRectGetWidth(frame)*.5;
        self.layer.masksToBounds=NO;

        _track=[CAShapeLayer layer];
        _track.fillColor=[UIColor clearColor].CGColor;
        _track.strokeColor=[UIColor colorWithWhite:1 alpha:.25].CGColor;
        _track.lineWidth=3.3;
        _track.lineCap=kCALineCapRound;
        [self.layer addSublayer:_track];

        _progress=[CAShapeLayer layer];
        _progress.fillColor=[UIColor clearColor].CGColor;
        _progress.strokeColor=[UIColor whiteColor].CGColor;
        _progress.lineWidth=3.3;
        _progress.lineCap=kCALineCapRound;
        _progress.shadowOffset=CGSizeZero;
        [self.layer addSublayer:_progress];

        _number=[[UILabel alloc] initWithFrame:CGRectZero];
        _number.font=[UIFont monospacedDigitSystemFontOfSize:10.3 weight:UIFontWeightBold];
        _number.textAlignment=NSTextAlignmentCenter;
        _number.textColor=[UIColor whiteColor];
        _number.adjustsFontSizeToFitWidth=YES;
        _number.minimumScaleFactor=.65;
        _number.backgroundColor=[UIColor clearColor];
        [self addSubview:_number];

        UIImage *bolt=[UIImage systemImageNamed:@"bolt.fill"];
        _bolt=[[UIImageView alloc] initWithImage:bolt];
        _bolt.contentMode=UIViewContentModeScaleAspectFit;
        _bolt.tintColor=[UIColor colorWithRed:.1 green:1 blue:.3 alpha:1];
        _bolt.hidden=YES;
        [self addSubview:_bolt];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w=CGRectGetWidth(self.bounds),h=CGRectGetHeight(self.bounds);
    CGFloat d=MIN(w,h);
    CGPoint c=CGPointMake(w*.5,h*.5);
    self.layer.cornerRadius=d*.5;
    CGFloat radius=d*.5-3;
    UIBezierPath *p=[UIBezierPath bezierPathWithArcCenter:c radius:radius
                    startAngle:-M_PI_2 endAngle:3*M_PI_2 clockwise:YES];
    self.track.frame=self.bounds;
    self.track.path=p.CGPath;
    self.progress.frame=self.bounds;
    self.progress.path=p.CGPath;
    BOOL charging=!self.bolt.hidden;
    self.bolt.frame=CGRectMake((w-11)*.5,4,11,12);
    self.number.frame=charging ? CGRectMake(4,18,w-8,15) : CGRectMake(3,10,w-6,19);
}
- (void)showLevel:(float)level charging:(BOOL)charging {
    UIColor *color=charging ?
       [UIColor colorWithRed:.15 green:1 blue:.28 alpha:1] : [UIColor whiteColor];
    CGFloat fraction=level<0 ? 0 : MIN(1,MAX(0,level));
    self.progress.strokeColor=color.CGColor;
    self.progress.strokeEnd=fraction;
    self.progress.shadowColor=color.CGColor;
    self.progress.shadowOpacity=charging ? .95 : .05;
    self.progress.shadowRadius=charging ? 6 : 1;
    self.number.text=(level<0) ? @"--%" : [NSString stringWithFormat:@"%.0f%%",roundf(level*100)];
    self.number.textColor=color;
    self.bolt.tintColor=color;
    self.bolt.hidden=!charging;
    [self setNeedsLayout];
}
@end

@interface KFNGlobalPassThroughWindow : UIWindow
@end
@implementation KFNGlobalPassThroughWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    (void)point; (void)event;
    return nil;
}
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)_canBecomeKeyWindow { return NO; }
- (BOOL)_canAffectStatusBarAppearance { return NO; }
+ (BOOL)_isSecure { return YES; }
- (BOOL)_isSecure { return YES; }
- (BOOL)_shouldCreateContextAsSecure { return YES; }
@end

@interface KFNGlobalBatteryManager : NSObject
@property(nonatomic,strong) KFNGlobalPassThroughWindow *window;
@property(nonatomic,strong) UIViewController *controller;
@property(nonatomic,strong) KFNGlobalRing *ring;
@property(nonatomic,strong) NSTimer *timer;
- (void)start;
- (void)reload;
- (void)refresh;
+ (instancetype)shared;
@end

@implementation KFNGlobalBatteryManager
+ (instancetype)shared {
    static KFNGlobalBatteryManager *instance;
    static dispatch_once_t once;
    dispatch_once(&once,^{ instance=[KFNGlobalBatteryManager new]; });
    return instance;
}
- (void)start {
    if (self.window) { [self reload]; return; }
    UIWindowScene *scene=nil;
    if (@available(iOS 13.0,*)) {
        for (UIScene *candidate in [UIApplication sharedApplication].connectedScenes) {
            if ([candidate isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *ws=(UIWindowScene *)candidate;
                if (ws.screen==[UIScreen mainScreen]) { scene=ws; break; }
                if (!scene) scene=ws;
            }
        }
    }
    CGRect bounds=[UIScreen mainScreen].bounds;
    self.window=scene ? [[KFNGlobalPassThroughWindow alloc] initWithWindowScene:scene]
                      : [[KFNGlobalPassThroughWindow alloc] initWithFrame:bounds];
    self.window.frame=bounds;
    self.window.windowLevel=10000;
    self.window.backgroundColor=[UIColor clearColor];
    self.window.opaque=NO;
    self.window.userInteractionEnabled=NO;

    self.controller=[UIViewController new];
    self.window.rootViewController=self.controller;
    self.controller.view.backgroundColor=[UIColor clearColor];
    self.controller.view.userInteractionEnabled=NO;
    self.controller.view.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;

    // Cover only the small existing status area at the left edge.
    // In contrast to the former lock-screen-only ring, this window stays up
    // while the user moves between SpringBoard, Home Screen and apps.
    self.ring=[[KFNGlobalRing alloc] initWithFrame:CGRectMake(8,5,38,38)];
    self.ring.autoresizingMask=UIViewAutoresizingFlexibleRightMargin|UIViewAutoresizingFlexibleBottomMargin;
    [self.controller.view addSubview:self.ring];

    [UIDevice currentDevice].batteryMonitoringEnabled=YES;
    NSNotificationCenter *nc=[NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(batteryChanged:)
              name:UIDeviceBatteryStateDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(batteryChanged:)
              name:UIDeviceBatteryLevelDidChangeNotification object:nil];
    self.timer=[NSTimer timerWithTimeInterval:8 target:self
                 selector:@selector(refresh) userInfo:nil repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:self.timer forMode:NSRunLoopCommonModes];
    [self reload];
}
- (void)batteryChanged:(NSNotification *)notification {
    (void)notification;
    [self refresh];
}
- (void)reload {
    BOOL enabled=KFNSBEnabled();
    self.window.hidden=!enabled;
    if (enabled) [self refresh];
}
- (void)refresh {
    if (!self.window || self.window.hidden) return;
    UIDevice *dev=[UIDevice currentDevice];
    BOOL charging=(dev.batteryState==UIDeviceBatteryStateCharging ||
                   dev.batteryState==UIDeviceBatteryStateFull);
    [self.ring showLevel:dev.batteryLevel charging:charging];
}
@end

static void KFNGlobalBatteryPrefsChanged(CFNotificationCenterRef center,void *observer,
                CFStringRef name,const void *object,CFDictionaryRef info) {
    (void)center;(void)observer;(void)name;(void)object;(void)info;
    dispatch_async(dispatch_get_main_queue(), ^{
        [[KFNGlobalBatteryManager shared] reload];
    });
}

%hook SpringBoard
- (void)applicationDidFinishLaunching:(id)application {
    %orig;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(1.3 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [[KFNGlobalBatteryManager shared] start];
    });
}
%end

%ctor {
    @autoreleasepool {
        if (![[[NSBundle mainBundle] bundleIdentifier]
                       isEqualToString:@"com.apple.springboard"]) return;
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
             NULL,KFNGlobalBatteryPrefsChanged,KFNSBNotify,NULL,
             CFNotificationSuspensionBehaviorDeliverImmediately);
        %init;
    }
}
