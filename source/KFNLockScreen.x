#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>

// KFN Blue Reference Layout 1.4.1
// Visual-only overlay in SpringBoard. Never hooks authentication or touch handling.
static CFStringRef const KFNDomain = CFSTR("com.roboa.ios26spoofer");
static CFStringRef const KFNChanged = CFSTR("com.roboa.ios26spoofer/preferences.changed");
static const void *KFNOverlayKey = &KFNOverlayKey;
static const void *KFNOriginalTimeAlphaKey = &KFNOriginalTimeAlphaKey;
static const void *KFNOriginalTimeHiddenKey = &KFNOriginalTimeHiddenKey;
static __weak UIViewController *KFNCoverSheet;
static BOOL KFNTransitioningOut=NO;

static BOOL KFNFlag(CFStringRef key, BOOL fallback) {
    CFTypeRef value = CFPreferencesCopyAppValue(key, KFNDomain);
    if (!value) return fallback;
    BOOL result = fallback;
    if (CFGetTypeID(value) == CFBooleanGetTypeID()) result = CFBooleanGetValue((CFBooleanRef)value);
    CFRelease(value);
    return result;
}

static NSString *KFNValue(CFStringRef key, NSString *fallback) {
    CFTypeRef value = CFPreferencesCopyAppValue(key, KFNDomain);
    if (!value) return fallback;
    NSString *result = fallback;
    if (CFGetTypeID(value) == CFStringGetTypeID()) {
        NSString *input = (__bridge NSString *)value;
        if (input.length && input.length < 101) result = [input copy];
    }
    CFRelease(value);
    return result;
}

static CGFloat KFNNumeric(CFStringRef key, CGFloat fallback, CGFloat min, CGFloat max) {
    NSString *value = KFNValue(key, @"");
    if (!value.length) return fallback;
    NSScanner *scanner = [NSScanner scannerWithString:value];
    double number = 0;
    if (![scanner scanDouble:&number] || !scanner.isAtEnd) return fallback;
    if (!isfinite(number)) return fallback;
    return MIN(max, MAX(min, number));
}

static UIColor *KFNColor(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

// Keep authentication and native gestures fully under iOS control.
// Some iOS 16 builds do not expose exactly the same lock-state selector.
static BOOL KFNLocked(void) {
    Class klass=NSClassFromString(@"SBLockScreenManager");
    SEL shared=NSSelectorFromString(@"sharedInstance");
    id manager=(klass && [klass respondsToSelector:shared]) ?
        ((id (*)(id,SEL))objc_msgSend)((id)klass,shared) : nil;
    if (!manager) return YES; // CoverSheet lifecycle remains the fallback.
    for (NSString *name in @[@"isPasscodeLockVisible",@"isPasscodeVisible"]) {
        SEL selector=NSSelectorFromString(name);
        if ([manager respondsToSelector:selector] &&
            ((BOOL (*)(id,SEL))objc_msgSend)(manager,selector)) return NO;
    }
    for (NSString *name in @[@"isUILocked", @"isLocked"]) {
        SEL selector=NSSelectorFromString(name);
        if ([manager respondsToSelector:selector]) {
            return ((BOOL (*)(id,SEL))objc_msgSend)(manager,selector);
        }
    }
    return YES; // Only when no supported lock-state getter is present.
}

static void KFNStrokeDigit(UIBezierPath *p, unichar c, CGFloat x, CGFloat y,
                           CGFloat width, CGFloat height) {
    CGFloat l=x+6, r=x+width-6, m=x+width/2, t=y+4, b=y+height-4, v=(b-t), a=width/2-6;
    switch (c) {
        case '0': {
            [p moveToPoint:CGPointMake(m,t)];
            [p addCurveToPoint:CGPointMake(r,y+height/2) controlPoint1:CGPointMake(r+2,t) controlPoint2:CGPointMake(r,y+v*.28)];
            [p addCurveToPoint:CGPointMake(m,b) controlPoint1:CGPointMake(r,b-v*.22) controlPoint2:CGPointMake(r+2,b)];
            [p addCurveToPoint:CGPointMake(l,y+height/2) controlPoint1:CGPointMake(l-2,b) controlPoint2:CGPointMake(l,b-v*.28)];
            [p addCurveToPoint:CGPointMake(m,t) controlPoint1:CGPointMake(l,t+v*.22) controlPoint2:CGPointMake(l-2,t)];
            [p closePath]; break;
        }
        case '1':
            [p moveToPoint:CGPointMake(l+2,t+37)];
            [p addLineToPoint:CGPointMake(m+5,t)];
            [p addLineToPoint:CGPointMake(m+5,b)];
            break;
        case '2':
            [p moveToPoint:CGPointMake(l+1,t+52)];
            [p addCurveToPoint:CGPointMake(m,t) controlPoint1:CGPointMake(l-2,t+10) controlPoint2:CGPointMake(l+7,t)];
            [p addCurveToPoint:CGPointMake(r,t+58) controlPoint1:CGPointMake(r-6,t) controlPoint2:CGPointMake(r+4,t+17)];
            [p addCurveToPoint:CGPointMake(l,b) controlPoint1:CGPointMake(r,b-v*.34) controlPoint2:CGPointMake(l,b-v*.20)];
            [p addLineToPoint:CGPointMake(r,b)]; break;
        case '3':
            [p moveToPoint:CGPointMake(l,t+24)];
            [p addCurveToPoint:CGPointMake(r-2,t+v*.22) controlPoint1:CGPointMake(m-4,t-12) controlPoint2:CGPointMake(r+6,t+8)];
            [p addCurveToPoint:CGPointMake(m,t+v*.49) controlPoint1:CGPointMake(r,t+v*.4) controlPoint2:CGPointMake(m+6,t+v*.48)];
            [p addCurveToPoint:CGPointMake(r-2,b-v*.23) controlPoint1:CGPointMake(r+4,t+v*.5) controlPoint2:CGPointMake(r+4,b-v*.4)];
            [p addCurveToPoint:CGPointMake(l,b-24) controlPoint1:CGPointMake(r+4,b+7) controlPoint2:CGPointMake(m-4,b+12)]; break;
        case '4':
            [p moveToPoint:CGPointMake(r-4,b)]; [p addLineToPoint:CGPointMake(r-4,t)];
            [p moveToPoint:CGPointMake(r-4,t+v*.64)]; [p addLineToPoint:CGPointMake(l,t+v*.64)];
            [p addLineToPoint:CGPointMake(l+width*.55,t)]; break;
        case '5':
            [p moveToPoint:CGPointMake(r,t)]; [p addLineToPoint:CGPointMake(l+2,t)];
            [p addLineToPoint:CGPointMake(l+2,t+v*.44)];
            [p addCurveToPoint:CGPointMake(r,b-v*.23) controlPoint1:CGPointMake(r-2,t+v*.37) controlPoint2:CGPointMake(r+4,t+v*.59)];
            [p addCurveToPoint:CGPointMake(l,b-20) controlPoint1:CGPointMake(r+2,b+4) controlPoint2:CGPointMake(m-5,b+9)]; break;
        case '6':
            [p moveToPoint:CGPointMake(r-3,t+14)];
            [p addCurveToPoint:CGPointMake(l,t+v*.57) controlPoint1:CGPointMake(m+3,t-6) controlPoint2:CGPointMake(l,t+v*.15)];
            [p addCurveToPoint:CGPointMake(m,b) controlPoint1:CGPointMake(l,b) controlPoint2:CGPointMake(l+8,b+1)];
            [p addCurveToPoint:CGPointMake(r,b-v*.21) controlPoint1:CGPointMake(r+3,b) controlPoint2:CGPointMake(r,b-v*.05)];
            [p addCurveToPoint:CGPointMake(l,t+v*.57) controlPoint1:CGPointMake(r,t+v*.52) controlPoint2:CGPointMake(l,t+v*.47)]; break;
        case '7':
            [p moveToPoint:CGPointMake(l,t)]; [p addLineToPoint:CGPointMake(r,t)];
            [p addLineToPoint:CGPointMake(m-6,b)]; break;
        case '8': {
            // Two tall loops, narrowed at the middle like the supplied reference.
            CGFloat mid=t+v*.49;
            [p moveToPoint:CGPointMake(m,mid)];
            [p addCurveToPoint:CGPointMake(m,t) controlPoint1:CGPointMake(l-7,mid-v*.12) controlPoint2:CGPointMake(l-4,t-2)];
            [p addCurveToPoint:CGPointMake(m,mid) controlPoint1:CGPointMake(r+4,t-2) controlPoint2:CGPointMake(r+7,mid-v*.12)];
            [p closePath];
            [p moveToPoint:CGPointMake(m,mid)];
            [p addCurveToPoint:CGPointMake(m,b) controlPoint1:CGPointMake(l-9,mid+v*.12) controlPoint2:CGPointMake(l-6,b+3)];
            [p addCurveToPoint:CGPointMake(m,mid) controlPoint1:CGPointMake(r+6,b+3) controlPoint2:CGPointMake(r+9,mid+v*.12)];
            [p closePath]; break;
        }
        case '9':
            [p moveToPoint:CGPointMake(r,t+v*.43)];
            [p addCurveToPoint:CGPointMake(m,t) controlPoint1:CGPointMake(r,t+v*.14) controlPoint2:CGPointMake(r-4,t)];
            [p addCurveToPoint:CGPointMake(l,t+v*.22) controlPoint1:CGPointMake(l+7,t) controlPoint2:CGPointMake(l-3,t+v*.08)];
            [p addCurveToPoint:CGPointMake(r,t+v*.43) controlPoint1:CGPointMake(l-5,t+v*.44) controlPoint2:CGPointMake(r,t+v*.58)];
            [p addCurveToPoint:CGPointMake(l,b-13) controlPoint1:CGPointMake(r,b-v*.03) controlPoint2:CGPointMake(m,b+6)];
            break;
        case ':': {
            CGFloat rr=5;
            [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x+width/2-rr,t+v*.28-rr,rr*2,rr*2)]];
            [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x+width/2-rr,t+v*.72-rr,rr*2,rr*2)]];
            break;
        }
        default: break;
    }
    (void)a;
}


// KFN_WALLPAPER_142: Settings-only custom background shared with SpringBoard.
static NSString *const KFNPhotoFile = @"/var/mobile/Library/Preferences/com.roboa.ios26spoofer-lockscreen.jpg";
static UIColor *KFNHexBackground(NSString *hex) {
    NSString *s = [[hex stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
                   stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (s.length != 6) return [UIColor colorWithRed:.02 green:.07 blue:.23 alpha:1];
    unsigned int rgb=0;
    NSScanner *scanner=[NSScanner scannerWithString:s];
    if (![scanner scanHexInt:&rgb] || !scanner.isAtEnd) return [UIColor colorWithRed:.02 green:.07 blue:.23 alpha:1];
    return [UIColor colorWithRed:((rgb>>16)&255)/255.0
                           green:((rgb>>8)&255)/255.0
                            blue:(rgb&255)/255.0 alpha:1];
}


/* KFN_CIRCULAR_BATTERY_150B2
 * Rounded battery indicator: white without charger, green + bolt while
 * charging, with the actual charge percentage in both states.
 * View only, never changes native battery APIs or lock authentication.
 */
@interface KFNCircularBatteryView : UIView
@property(nonatomic,strong) CAShapeLayer *ringTrack;
@property(nonatomic,strong) CAShapeLayer *ringProgress;
@property(nonatomic,strong) UILabel *percentLabel;
@property(nonatomic,strong) UIImageView *lightning;
- (void)refreshLevel:(float)level charging:(BOOL)charging;
@end

@implementation KFNCircularBatteryView
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        self.backgroundColor=[UIColor clearColor];
        self.opaque=NO;
        self.userInteractionEnabled=NO;

        _ringTrack=[CAShapeLayer layer];
        _ringTrack.fillColor=[UIColor clearColor].CGColor;
        _ringTrack.strokeColor=[UIColor colorWithWhite:1 alpha:.25].CGColor;
        _ringTrack.lineWidth=4.4;
        _ringTrack.lineCap=kCALineCapRound;
        [self.layer addSublayer:_ringTrack];

        _ringProgress=[CAShapeLayer layer];
        _ringProgress.fillColor=[UIColor clearColor].CGColor;
        _ringProgress.strokeColor=[UIColor whiteColor].CGColor;
        _ringProgress.lineWidth=4.4;
        _ringProgress.lineCap=kCALineCapRound;
        _ringProgress.shadowColor=[UIColor greenColor].CGColor;
        _ringProgress.shadowOffset=CGSizeZero;
        [self.layer addSublayer:_ringProgress];

        _percentLabel=[[UILabel alloc] initWithFrame:CGRectZero];
        _percentLabel.textColor=[UIColor whiteColor];
        _percentLabel.font=[UIFont monospacedDigitSystemFontOfSize:14
                                                             weight:UIFontWeightSemibold];
        _percentLabel.textAlignment=NSTextAlignmentCenter;
        _percentLabel.adjustsFontSizeToFitWidth=YES;
        _percentLabel.minimumScaleFactor=.65;
        [self addSubview:_percentLabel];

        UIImage *bolt=[UIImage systemImageNamed:@"bolt.fill"];
        _lightning=[[UIImageView alloc] initWithImage:bolt];
        _lightning.contentMode=UIViewContentModeScaleAspectFit;
        _lightning.tintColor=[UIColor greenColor];
        _lightning.hidden=YES;
        [self addSubview:_lightning];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat size=MIN(CGRectGetWidth(self.bounds),CGRectGetHeight(self.bounds));
    if (size<12) return;
    CGPoint center=CGPointMake(CGRectGetMidX(self.bounds),CGRectGetMidY(self.bounds));
    CGFloat radius=size*.5-4.6;
    UIBezierPath *circle=[UIBezierPath bezierPathWithArcCenter:center radius:radius
                   startAngle:-M_PI_2 endAngle:(3*M_PI_2) clockwise:YES];
    self.ringTrack.frame=self.bounds;
    self.ringProgress.frame=self.bounds;
    self.ringTrack.path=circle.CGPath;
    self.ringProgress.path=circle.CGPath;
    self.percentLabel.frame=CGRectMake(5,self.lightning.hidden ? (size-19)*.5 : size*.43,
                                       size-10,20);
    self.lightning.frame=CGRectMake((size-16)*.5, size*.18,16,15);
}
- (void)refreshLevel:(float)level charging:(BOOL)charging {
    UIColor *color=charging ?
         [UIColor colorWithRed:.12 green:1 blue:.30 alpha:1] : [UIColor whiteColor];
    CGFloat fraction=(level<0) ? 0 : MIN(1,MAX(0,level));
    self.ringProgress.strokeEnd=fraction;
    self.ringProgress.strokeColor=color.CGColor;
    self.ringProgress.shadowColor=color.CGColor;
    self.ringProgress.shadowOpacity=charging ? .85 : .12;
    self.ringProgress.shadowRadius=charging ? 9 : 2;
    self.percentLabel.textColor=color;
    self.percentLabel.text=(level<0) ? @"--%" :
            [NSString stringWithFormat:@"%.0f%%",roundf(level*100.0f)];
    self.lightning.tintColor=color;
    self.lightning.hidden=!charging;
    [self setNeedsLayout];
}
@end

@interface KFNReferenceLockView : UIView
@property(nonatomic,strong) CALayer *wallpaper;
@property(nonatomic,strong) CAGradientLayer *base;
@property(nonatomic,strong) CAGradientLayer *topLight;
@property(nonatomic,strong) CAGradientLayer *bottomLight;
@property(nonatomic,strong) CAGradientLayer *blueRim;
@property(nonatomic,strong) CAShapeLayer *faintLines;
@property(nonatomic,strong) CAShapeLayer *digits;
@property(nonatomic,strong) UILabel *tallClock;
@property(nonatomic,assign) BOOL clockOnlyMode;
@property(nonatomic,strong) UIImageView *topLockIcon;
@property(nonatomic,strong) UILabel *date;
@property(nonatomic,strong) KFNCircularBatteryView *circularBattery;
@property(nonatomic,strong) UILabel *battery;
@property(nonatomic,strong) UILabel *batteryCaption;
@property(nonatomic,strong) UIView *batteryBar;
@property(nonatomic,strong) UIView *batteryFill;
@property(nonatomic,strong) NSArray<UILabel *> *tasks;
@property(nonatomic,strong) UIView *leftButton;
@property(nonatomic,strong) UIView *rightButton;
@property(nonatomic,strong) NSTimer *updateTimer;
@property(nonatomic,copy) NSString *currentTime;
- (void)reloadReference;
@end

@implementation KFNReferenceLockView
- (UILabel *)makeLabel:(CGFloat)size color:(UIColor *)color {
    UILabel *v=[[UILabel alloc] initWithFrame:CGRectZero];
    v.textColor=color;
    v.font=[UIFont fontWithName:@"HelveticaNeue-Light" size:size] ?: [UIFont systemFontOfSize:size weight:UIFontWeightLight];
    v.backgroundColor=[UIColor clearColor];
    v.adjustsFontSizeToFitWidth=YES;
    v.minimumScaleFactor=.72;
    [self addSubview:v];
    return v;
}
- (UIView *)circleWithSymbol:(NSString *)symbol {
    UIView *circle=[[UIView alloc] initWithFrame:CGRectZero];
    circle.backgroundColor=KFNColor(.54,.58,.68,.48);
    circle.layer.cornerRadius=24;
    circle.layer.borderWidth=.7;
    circle.layer.borderColor=KFNColor(.8,.9,1,.14).CGColor;
    UIImage *img=[UIImage systemImageNamed:symbol];
    UIImageView *view=[[UIImageView alloc] initWithImage:[img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
    view.contentMode=UIViewContentModeScaleAspectFit;
    view.tintColor=KFNColor(.86,.93,1,.9);
    view.frame=CGRectMake(12,12,24,24);
    [circle addSubview:view];
    [self addSubview:circle];
    return circle;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        self.userInteractionEnabled=NO;
        self.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        self.backgroundColor=KFNColor(.018,.039,.12,1);
        self.clipsToBounds=YES;
        UIColor *cyan=KFNColor(.43,.85,1,1);
        self.base=[CAGradientLayer layer];
        self.base.colors=@[(__bridge id)KFNColor(.006,.018,.045,1).CGColor,
                           (__bridge id)KFNColor(.013,.045,.20,1).CGColor,
                           (__bridge id)KFNColor(.007,.024,.095,1).CGColor];
        self.base.locations=@[@0,@.38,@1];
        self.base.startPoint=CGPointMake(0,0); self.base.endPoint=CGPointMake(1,1);
        [self.layer addSublayer:self.base];
        self.topLight=[CAGradientLayer layer];
        self.topLight.type=kCAGradientLayerRadial;
        self.topLight.colors=@[(__bridge id)KFNColor(.015,.32,1,.84).CGColor,
                               (__bridge id)KFNColor(.004,.19,.75,.38).CGColor,
                               (__bridge id)KFNColor(.001,.04,.25,0).CGColor];
        self.topLight.locations=@[@0,@.48,@1];
        self.topLight.startPoint=CGPointMake(.68,.17);
        self.topLight.endPoint=CGPointMake(.09,.92);
        [self.layer addSublayer:self.topLight];
        self.bottomLight=[CAGradientLayer layer];
        self.bottomLight.type=kCAGradientLayerRadial;
        self.bottomLight.colors=@[(__bridge id)KFNColor(0,.56,1,.76).CGColor,
                                  (__bridge id)KFNColor(.005,.30,1,.41).CGColor,
                                  (__bridge id)KFNColor(0,.04,.16,0).CGColor];
        self.bottomLight.locations=@[@0,@.42,@1];
        self.bottomLight.startPoint=CGPointMake(.08,.88);
        self.bottomLight.endPoint=CGPointMake(.87,.23);
        [self.layer addSublayer:self.bottomLight];
        self.blueRim=[CAGradientLayer layer];
        self.blueRim.type=kCAGradientLayerRadial;
        self.blueRim.colors=@[(__bridge id)KFNColor(.0,.32,1,.5).CGColor,
                              (__bridge id)KFNColor(.03,.14,.56,.20).CGColor,
                              (__bridge id)KFNColor(0,.01,.05,0).CGColor];
        self.blueRim.startPoint=CGPointMake(.84,.98);
        self.blueRim.endPoint=CGPointMake(.2,.34);
        [self.layer addSublayer:self.blueRim];
        self.faintLines=[CAShapeLayer layer];
        self.faintLines.fillColor=nil;
        self.faintLines.strokeColor=KFNColor(.25,.59,1,.032).CGColor;
        self.faintLines.lineWidth=.7;
        [self.layer addSublayer:self.faintLines];
        self.digits=[CAShapeLayer layer];
        self.digits.fillColor=nil;
        self.digits.strokeColor=cyan.CGColor;
        self.digits.lineWidth=7.7;
        self.digits.lineCap=kCALineCapRound;
        self.digits.lineJoin=kCALineJoinRound;
        self.digits.shadowColor=KFNColor(.05,.55,1,1).CGColor;
        self.digits.shadowOpacity=.24;
        self.digits.shadowRadius=14;
        self.digits.shadowOffset=CGSizeZero;
        [self.layer addSublayer:self.digits];
        // Original reference-inspired large clock; view does not intercept touches.
        self.tallClock=[self makeLabel:280 color:KFNColor(.51,.51,.53,.94)];
        self.tallClock.font=[UIFont fontWithName:@"HelveticaNeue-CondensedBold" size:280]
                            ?: [UIFont systemFontOfSize:280 weight:UIFontWeightHeavy];
        self.tallClock.textAlignment=NSTextAlignmentCenter;
        self.tallClock.adjustsFontSizeToFitWidth=NO;
        self.tallClock.lineBreakMode=NSLineBreakByClipping;
        self.tallClock.layer.shadowColor=[UIColor whiteColor].CGColor;
        self.tallClock.layer.shadowOpacity=.10;
        self.tallClock.layer.shadowRadius=3;
        UIImage *symbol=[UIImage systemImageNamed:@"lock.fill"];
        self.topLockIcon=[[UIImageView alloc] initWithImage:
            [symbol imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
        self.topLockIcon.tintColor=[UIColor whiteColor];
        self.topLockIcon.contentMode=UIViewContentModeScaleAspectFit;
        [self addSubview:self.topLockIcon];
        self.date=[self makeLabel:15 color:KFNColor(.58,.87,1,.88)];
        self.date.textAlignment=NSTextAlignmentCenter;
        self.battery=[self makeLabel:12 color:KFNColor(.53,.84,1,.95)];
        self.batteryCaption=[self makeLabel:11 color:KFNColor(.50,.78,.96,.75)];
        self.batteryBar=[[UIView alloc] initWithFrame:CGRectZero];
        self.batteryBar.backgroundColor=KFNColor(.17,.48,.74,.5);
        self.batteryBar.layer.cornerRadius=3;
        [self addSubview:self.batteryBar];
        self.batteryFill=[[UIView alloc] initWithFrame:CGRectZero];
        self.batteryFill.backgroundColor=cyan;
        self.batteryFill.layer.cornerRadius=3;
        [self.batteryBar addSubview:self.batteryFill];
        NSMutableArray *taskArray=[NSMutableArray array];
        for(int i=0;i<3;i++) {
            UILabel *task=[self makeLabel:10.8 color:KFNColor(.60,.86,1,.9)];
            task.lineBreakMode=NSLineBreakByTruncatingTail;
            [taskArray addObject:task];
        }
        self.tasks=taskArray;
        self.leftButton=[self circleWithSymbol:@"camera.fill"];
        self.rightButton=[self circleWithSymbol:@"flashlight.on.fill"];
        self.userInteractionEnabled=NO; // Let iOS handle swipe, Face ID, passcode and shortcuts.
        // Insert the photo BETWEEN blue gradients and the cyan digits.
        // A UIImageView subview would cover all CAShapeLayer clock digits.
        self.wallpaper=[CALayer layer];
        self.wallpaper.contentsGravity=kCAGravityResizeAspectFill;
        self.wallpaper.masksToBounds=YES;
        [self.layer insertSublayer:self.wallpaper above:self.faintLines];
        // Draw above the wallpaper and keep the native lock controls untouched.
        self.circularBattery=[[KFNCircularBatteryView alloc] initWithFrame:CGRectZero];
        [self addSubview:self.circularBattery];
        [UIDevice currentDevice].batteryMonitoringEnabled=YES;
        [[NSNotificationCenter defaultCenter] addObserver:self
                    selector:@selector(kfnBatteryDidChange:)
                    name:UIDeviceBatteryStateDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                    selector:@selector(kfnBatteryDidChange:)
                    name:UIDeviceBatteryLevelDidChangeNotification object:nil];
        [self reloadReference];
        self.updateTimer=[NSTimer scheduledTimerWithTimeInterval:10 target:self selector:@selector(updateLive)
                                                       userInfo:nil repeats:YES];
    }
    return self;
}
- (void)willMoveToSuperview:(UIView *)newSuperview {
    if (!newSuperview) { [self.updateTimer invalidate]; self.updateTimer=nil; }
    [super willMoveToSuperview:newSuperview];
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self.updateTimer invalidate];
}
- (void)kfnBatteryDidChange:(NSNotification *)notification {
    if ([NSThread isMainThread]) {
        [self updateLive];
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{ [self updateLive]; });
    }
    (void)notification;
}
- (void)reloadBackground {
    NSString *mode=KFNValue(CFSTR("lockBackgroundMode"), @"gradient");
    BOOL usePhoto=[mode isEqualToString:@"photo"];
    BOOL useSolid=[mode isEqualToString:@"solid"];
    UIImage *image=usePhoto?[UIImage imageWithContentsOfFile:KFNPhotoFile]:nil;
    if (usePhoto && !image) { usePhoto=NO; useSolid=NO; } // Safe fallback.
    self.wallpaper.hidden=!usePhoto;
    self.wallpaper.contents=usePhoto?(__bridge id)image.CGImage:nil;
    self.backgroundColor=useSolid?KFNHexBackground(KFNValue(CFSTR("lockBackgroundHex"),@"#081B54")):[UIColor clearColor];
    BOOL showGradient=!useSolid&&!usePhoto;
    BOOL tall=KFNFlag(CFSTR("lockTallClock"),YES);
    self.base.hidden=!showGradient;
    self.topLight.hidden=!showGradient || tall;
    self.bottomLight.hidden=!showGradient || tall;
    self.blueRim.hidden=!showGradient || tall;
    self.faintLines.hidden=!showGradient;
    if (self.clockOnlyMode) {
        self.base.hidden=YES;
        self.topLight.hidden=YES;
        self.bottomLight.hidden=YES;
        self.blueRim.hidden=YES;
        self.faintLines.hidden=YES;
        self.wallpaper.hidden=YES;
        self.backgroundColor=[UIColor clearColor];
    }
    if (tall && showGradient) {
        self.base.colors=@[(__bridge id)KFNColor(.075,.075,.084,1).CGColor,
                           (__bridge id)KFNColor(.13,.13,.14,1).CGColor,
                           (__bridge id)KFNColor(.038,.038,.046,1).CGColor];
        self.faintLines.strokeColor=KFNColor(.84,.84,.88,.17).CGColor;
        self.faintLines.lineWidth=1.15;
        self.faintLines.shadowColor=[UIColor whiteColor].CGColor;
        self.faintLines.shadowOpacity=.16;
        self.faintLines.shadowRadius=7;
    } else {
        self.base.colors=@[(__bridge id)KFNColor(.006,.018,.045,1).CGColor,
                           (__bridge id)KFNColor(.013,.045,.20,1).CGColor,
                           (__bridge id)KFNColor(.007,.024,.095,1).CGColor];
        self.faintLines.strokeColor=KFNColor(.25,.59,1,.032).CGColor;
        self.faintLines.lineWidth=.7;
        self.faintLines.shadowOpacity=0;
    }
}
- (void)reloadReference {
    CFPreferencesAppSynchronize(KFNDomain);
    [self reloadBackground];
    BOOL tall=KFNFlag(CFSTR("lockTallClock"),YES);
    BOOL showBattery=KFNFlag(CFSTR("lockBattery"),YES) && !tall;
    BOOL showTasks=KFNFlag(CFSTR("lockTasks"),YES) && !tall;
    self.digits.hidden=tall;
    // Avoid duplicate rings when the system-wide SpringBoard window is enabled.
    // Single indicator for the entire phone: no duplicate lock-screen ring.
    self.circularBattery.hidden=YES;
    self.tallClock.hidden=!tall;
    self.topLockIcon.hidden=!tall || self.clockOnlyMode;
    self.date.hidden=self.clockOnlyMode;
    // Retain native shortcut positions and touch targets in both styles.
    self.leftButton.hidden=self.clockOnlyMode;
    self.rightButton.hidden=self.clockOnlyMode;
    self.date.textColor=tall?[UIColor colorWithWhite:.97 alpha:1]:KFNColor(.58,.87,1,.88);
    self.date.font=tall ? [UIFont systemFontOfSize:20 weight:UIFontWeightMedium] :
                       [UIFont fontWithName:@"HelveticaNeue-Light" size:15];
    self.battery.hidden=!showBattery || self.clockOnlyMode;
    self.batteryCaption.hidden=!showBattery || self.clockOnlyMode;
    self.batteryBar.hidden=!showBattery || self.clockOnlyMode;
    NSArray *values=@[
      KFNValue(CFSTR("lockTask1"),KFNFlag(CFSTR("lockArabicUI"),YES)?@"تحضير للمراجعة":@"Prepare for Review"),
      KFNValue(CFSTR("lockTask2"),KFNFlag(CFSTR("lockArabicUI"),YES)?@"إنهاء التصميم":@"Finish my design"),
      KFNValue(CFSTR("lockTask3"),KFNFlag(CFSTR("lockArabicUI"),YES)?@"تحضير الفكرة":@"Prepare concept.")
    ];
    [self.tasks enumerateObjectsUsingBlock:^(UILabel *label, NSUInteger i, BOOL *stop) {
        label.hidden=!showTasks || self.clockOnlyMode;
        label.text=[@"◯  " stringByAppendingString:values[i]];
    }];
    [self updateLive];
}
- (void)updateLive {
    NSDateFormatter *fmt=[NSDateFormatter new];
    BOOL arabic=KFNFlag(CFSTR("lockArabicUI"),YES);
    fmt.locale=[NSLocale localeWithLocaleIdentifier:arabic?@"ar_JO":@"en_US_POSIX"];
    fmt.dateFormat=arabic?@"EEEE، d MMMM":@"EEE d MMM";
    self.date.text=[fmt stringFromDate:[NSDate date]];
    // ASCII numerals are required by the custom vector clock renderer.
    fmt.locale=[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    fmt.dateFormat=KFNFlag(CFSTR("lock24Hour"),YES) ? @"HH:mm" : @"hh:mm";
    NSString *time=[fmt stringFromDate:[NSDate date]];
    if (![time isEqualToString:self.currentTime]) {
        self.currentTime=time;
        [self setNeedsLayout];
    }
    UIDevice *device=[UIDevice currentDevice];
    float charge=device.batteryLevel;
    BOOL charging=(device.batteryState==UIDeviceBatteryStateCharging ||
                   device.batteryState==UIDeviceBatteryStateFull);
    [self.circularBattery refreshLevel:charge charging:charging];
    self.battery.text=(charge>=0)?[NSString stringWithFormat:@"◉  %.0f%%",charge*100.0f]:@"◉  --%";
    self.batteryCaption.text=KFNValue(CFSTR("lockBatteryLabel"),KFNFlag(CFSTR("lockArabicUI"),YES)?@"بطارية الآيفون":@"WH-1000XM5");
    NSString *displayTime=self.currentTime ?: @"6:11";
    if ([displayTime hasPrefix:@"0"]) displayTime=[displayTime substringFromIndex:1];
    self.tallClock.text=displayTime;
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w=CGRectGetWidth(self.bounds),h=CGRectGetHeight(self.bounds);
    if (w<150||h<300) return;
    self.wallpaper.frame=self.bounds;
    self.base.frame=self.bounds;
    self.topLight.frame=self.bounds;
    self.bottomLight.frame=self.bounds;
    self.blueRim.frame=self.bounds;
    BOOL tall=KFNFlag(CFSTR("lockTallClock"),YES);
    UIBezierPath *streaks=[UIBezierPath bezierPath];
    if (tall) {
        for (NSInteger i=0;i<5;i++) {
            CGFloat yy=h*(.13+i*.175);
            [streaks moveToPoint:CGPointMake(-w*.2,yy)];
            [streaks addCurveToPoint:CGPointMake(w*1.2,yy+h*.015)
                     controlPoint1:CGPointMake(w*.57,yy-h*.115)
                     controlPoint2:CGPointMake(w*.44,yy+h*.115)];
        }
    } else {
        for (NSInteger i=0;i<14;i++) {
            CGFloat x=(CGFloat)i*47-120;
            [streaks moveToPoint:CGPointMake(x,0)];
            [streaks addLineToPoint:CGPointMake(x+w*.4,h)];
        }
    }
    self.faintLines.frame=self.bounds;
    self.faintLines.path=streaks.CGPath;
    CGFloat yDate=tall ? MAX(self.safeAreaInsets.top+42,99) : MAX(self.safeAreaInsets.top+28,87);
    self.date.frame=CGRectMake(20,yDate,w-40,tall?32:23);
    // iPhone X: stay just below the notch/status area, away from centered date.
    self.circularBattery.frame=CGRectMake(16, MAX(51,self.safeAreaInsets.top+7),
                                         56,56);
    if (tall) {
        CGFloat top=MAX(yDate+54,h*.185);
        CGFloat clockHeight=MIN(h*.515,h-top-157);
        CGFloat fontSize=280;
        UIFont *font=[UIFont fontWithName:@"HelveticaNeue-CondensedBold" size:fontSize]
                      ?: [UIFont systemFontOfSize:fontSize weight:UIFontWeightHeavy];
        self.tallClock.font=font;
        NSString *display=self.tallClock.text ?: @"6:11";
        CGSize measured=[display sizeWithAttributes:@{NSFontAttributeName:font}];
        CGFloat nativeWidth=MAX(1,measured.width+16);
        CGFloat nativeHeight=font.lineHeight+20;
        self.tallClock.transform=CGAffineTransformIdentity;
        self.tallClock.bounds=CGRectMake(0,0,nativeWidth,nativeHeight);
        self.tallClock.center=CGPointMake(w*.5,top+clockHeight*.5);
        self.tallClock.transform=CGAffineTransformMakeScale((w-64)/nativeWidth,
                                                       clockHeight/nativeHeight);
        self.topLockIcon.frame=CGRectMake((w-18)*.5,yDate-45,18,24);
    }

    CGFloat clockTop=KFNNumeric(CFSTR("lockClockTop"),yDate+48,105,h*.30);
    CGFloat clockHeight=KFNNumeric(CFSTR("lockClockHeight"),MIN(318,h*.405),230,h*.52);
    CGFloat digitWidth=60,colonWidth=23,gap=11;
    CGFloat unitWidth=digitWidth*4+colonWidth+gap*4;
    CGFloat scaleX=(w-34)/unitWidth;
    CGFloat scaleY=clockHeight/310.0;
    UIBezierPath *path=[UIBezierPath bezierPath];
    NSString *time=self.currentTime ?: @"18:10";
    CGFloat x=0;
    for(NSUInteger i=0;i<time.length;i++) {
        unichar c=[time characterAtIndex:i];
        CGFloat cw=(c==':')?colonWidth:digitWidth;
        KFNStrokeDigit(path,c,x,0,cw,310);
        x+=cw+gap;
    }
    CGAffineTransform tf=CGAffineTransformMake(scaleX,0,0,scaleY,17,clockTop);
    [path applyTransform:tf];
    self.digits.frame=self.bounds;
    self.digits.path=path.CGPath;
    self.digits.lineWidth=7.3*MIN(scaleX,1.2);
    self.digits.hidden=tall;

    CGFloat panelTop=h-KFNNumeric(CFSTR("lockPanelOffset"),205,155,275);
    CGFloat leftX=21,leftWidth=(w-52)*.43;
    self.battery.frame=CGRectMake(leftX,panelTop,leftWidth,18);
    self.batteryCaption.frame=CGRectMake(leftX,panelTop+17,leftWidth+8,17);
    self.batteryBar.frame=CGRectMake(leftX,panelTop+44,leftWidth,5);
    float charge=[UIDevice currentDevice].batteryLevel;
    CGFloat fraction=charge<0 ? .75 : MAX(0,MIN(1,charge));
    self.batteryFill.frame=CGRectMake(0,0,leftWidth*fraction,5);
    CGFloat taskX=leftX+leftWidth+15;
    for(NSUInteger i=0;i<self.tasks.count;i++) {
        self.tasks[i].frame=CGRectMake(taskX,panelTop+i*17,w-taskX-8,17);
    }
    CGFloat buttonY=h-101;
    self.leftButton.frame=CGRectMake(40,buttonY,48,48);
    self.rightButton.frame=CGRectMake(w-88,buttonY,48,48);
}
@end


/*
 * Hide only the native lock-screen time, never the date, widgets,
 * passcode, Face ID, flashlight, camera or status bar clock.
 * Keep the original alpha to restore the system on disable/unlock.
 */
static void KFNSetTimeVisibility(UIView *v,BOOL hide) {
    if (!v) return;
    NSNumber *originalAlpha=objc_getAssociatedObject(v,KFNOriginalTimeAlphaKey);
    NSNumber *originalHidden=objc_getAssociatedObject(v,KFNOriginalTimeHiddenKey);
    if (hide) {
        if (!originalAlpha)
            objc_setAssociatedObject(v,KFNOriginalTimeAlphaKey,@(v.alpha),
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!originalHidden)
            objc_setAssociatedObject(v,KFNOriginalTimeHiddenKey,@(v.hidden),
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        // iOS 16's prominent clock may be displayed through a vibrancy
        // replica. Hide its owning time view, not only a UILabel.
        if (!v.hidden) v.hidden=YES;
        if (v.alpha>0.01) v.alpha=0;
    } else if (originalAlpha || originalHidden) {
        if (originalAlpha && fabs(v.alpha-originalAlpha.doubleValue)>.01)
            v.alpha=originalAlpha.doubleValue;
        if (originalHidden && v.hidden!=originalHidden.boolValue)
            v.hidden=originalHidden.boolValue;
        objc_setAssociatedObject(v,KFNOriginalTimeAlphaKey,nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(v,KFNOriginalTimeHiddenKey,nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
static BOOL KFNIsTimeString(NSString *text) {
    if (!text.length || text.length>12) return NO;
    static NSRegularExpression *exp=nil;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        exp=[NSRegularExpression regularExpressionWithPattern:
                @"^[0-9٠-٩۰-۹]{1,2}[:：][0-9٠-٩۰-۹]{2}(\\s*[AaPp][Mm])?$"
                options:0 error:NULL];
    });
    return [exp firstMatchInString:text options:0
                            range:NSMakeRange(0,text.length)]!=nil;
}
static void KFNHideTimeLabels(UIView *root,BOOL hide,NSUInteger depth) {
    if (!root || depth>8) return;
    if ([root isKindOfClass:[UILabel class]] && 
        KFNIsTimeString(((UILabel *)root).text)) {
        KFNSetTimeVisibility(root,hide);
        return;
    }
    for (UIView *child in root.subviews) KFNHideTimeLabels(child,hide,depth+1);
}
static void KFNSetSystemTimeInDateView(UIView *dateView,BOOL hide) {
    if (!dateView) return;
    Ivar timeIvar=class_getInstanceVariable([dateView class],"_timeLabel");
    if (timeIvar && ivar_getTypeEncoding(timeIvar)[0]=='@') {
        id clock=object_getIvar(dateView,timeIvar);
        if ([clock isKindOfClass:[UIView class]]) KFNSetTimeVisibility(clock,hide);
    }
    // iOS 16 may use other internal subviews; this is scoped
    // specifically to SBFLockScreenDateView.
    KFNHideTimeLabels(dateView,hide,0);
}
static void KFNSetSystemTimeInTree(UIView *node,BOOL hide,NSUInteger depth) {
    if (!node || depth>20) return;
    if ([node isKindOfClass:[KFNReferenceLockView class]]) return;
    // On iOS 16 the stock clock is owned by CSProminentTimeView.
    // SBFLockScreenDateView is a separate older/backward-compatible path.
    Class timeClass=NSClassFromString(@"CSProminentTimeView");
    if (timeClass && [node isKindOfClass:timeClass]) {
        KFNSetTimeVisibility(node,hide);
        return;
    }
    Class dateClass=NSClassFromString(@"SBFLockScreenDateView");
    if (dateClass && [node isKindOfClass:dateClass]) {
        KFNSetSystemTimeInDateView(node,hide);
        return;
    }
    for (UIView *child in node.subviews)
        KFNSetSystemTimeInTree(child,hide,depth+1);
}

static BOOL KFNCustomClockIsVisible(void) {
    if (!KFNCoverSheet || !KFNCoverSheet.isViewLoaded) return NO;
    UIView *host=KFNCoverSheet.view;
    if (!host.window) return NO;
    UIView *overlay=objc_getAssociatedObject(host,KFNOverlayKey);
    return overlay && overlay.superview!=nil && !overlay.hidden;
}

static void KFNSetProminentDisplayTime(UIView *displayView,BOOL hide) {
    if (!displayView) return;
    SEL sel=NSSelectorFromString(@"timeView");
    UIView *timeView=nil;
    if ([displayView respondsToSelector:sel]) {
        id result=((id (*)(id,SEL))objc_msgSend)(displayView,sel);
        if ([result isKindOfClass:[UIView class]]) timeView=(UIView *)result;
    }
    if (timeView) KFNSetTimeVisibility(timeView,hide);
    else KFNSetSystemTimeInTree(displayView,hide,0);
}

static void KFNRefresh(UIViewController *vc) {
    if (!vc||!vc.isViewLoaded) return;
    UIView *host=vc.view;
    KFNReferenceLockView *view=objc_getAssociatedObject(host,KFNOverlayKey);
    BOOL themed=KFNFlag(CFSTR("lockThemeEnabled"),NO);
    BOOL replaceClock=KFNFlag(CFSTR("lockReplaceNativeClock"),YES);
    // CoverSheet stays onscreen after Face ID authentication. The previous
    // isUILocked gate dropped the custom clock while still visibly locked.
    // Use the controller's actual onscreen lifecycle instead.
    BOOL visible=(themed||replaceClock)&&host.window!=nil;
    if (!visible) {
        KFNSetSystemTimeInTree(host,NO,0);
        if (view) {
            [view removeFromSuperview];
            objc_setAssociatedObject(host,KFNOverlayKey,nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    BOOL clockOnly=!themed;
    if (!view) {
        view=[[KFNReferenceLockView alloc] initWithFrame:host.bounds];
        view.clockOnlyMode=clockOnly;
        objc_setAssociatedObject(host,KFNOverlayKey,view,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [host addSubview:view];
        [view reloadReference];
    } else if (view.clockOnlyMode!=clockOnly) {
        view.clockOnlyMode=clockOnly;
        [view reloadReference];
    }
    if (!CGRectEqualToRect(view.frame,host.bounds)) view.frame=host.bounds;
    [host bringSubviewToFront:view];
    // Never hide stock time before a replacement is in place.
    KFNSetSystemTimeInTree(host,replaceClock,0);
}
static void KFNPrefsChanged(CFNotificationCenterRef center, void *observer, CFStringRef name,
                            const void *object, CFDictionaryRef userInfo) {
    CFPreferencesAppSynchronize(KFNDomain);
    dispatch_async(dispatch_get_main_queue(), ^{
        if (KFNCoverSheet) {
            KFNRefresh(KFNCoverSheet);
            KFNReferenceLockView *overlay=objc_getAssociatedObject(KFNCoverSheet.view,KFNOverlayKey);
            [overlay reloadReference];
        }
    });
}
%group KFNBlueReferenceGroup
%hook CSCoverSheetViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    KFNCoverSheet=(UIViewController *)self;
    KFNTransitioningOut=NO;
    KFNRefresh((UIViewController *)self);
}
- (void)viewDidLayoutSubviews {
    %orig;
    if (KFNCoverSheet==(UIViewController *)self) KFNRefresh((UIViewController *)self);
}
- (void)viewWillDisappear:(BOOL)animated {
    // Keep the clock during an interactive upward swipe.
    KFNTransitioningOut=YES;
    %orig;
}
- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    // Remove after the cover sheet really disappeared.
    KFNTransitioningOut=NO;
    UIView *host=((UIViewController *)self).view;
    KFNSetSystemTimeInTree(host,NO,0);
    KFNReferenceLockView *view=objc_getAssociatedObject(host,KFNOverlayKey);
    [view removeFromSuperview];
    objc_setAssociatedObject(host,KFNOverlayKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (KFNCoverSheet==(UIViewController *)self) KFNCoverSheet=nil;
}
%end
%end

%group KFNIOS16ProminentClockGroup
%hook CSProminentTimeView
- (void)layoutSubviews {
    %orig;
    KFNSetTimeVisibility((UIView *)self,KFNCustomClockIsVisible() &&
                         KFNFlag(CFSTR("lockReplaceNativeClock"),YES));
}
- (void)didMoveToWindow {
    %orig;
    KFNSetTimeVisibility((UIView *)self,KFNCustomClockIsVisible() &&
                         KFNFlag(CFSTR("lockReplaceNativeClock"),YES));
}
%end
%hook CSProminentDisplayView
- (void)layoutSubviews {
    %orig;
    KFNSetProminentDisplayTime((UIView *)self,KFNCustomClockIsVisible() &&
                               KFNFlag(CFSTR("lockReplaceNativeClock"),YES));
}
%end
%end

%group KFNNativeDateClockGroup
%hook SBFLockScreenDateView
- (void)layoutSubviews {
    %orig;
    BOOL hasCustomClock=KFNCoverSheet && KFNCoverSheet.isViewLoaded &&
       objc_getAssociatedObject(KFNCoverSheet.view,KFNOverlayKey)!=nil;
    KFNSetSystemTimeInDateView((UIView *)self,
        hasCustomClock && KFNFlag(CFSTR("lockReplaceNativeClock"),YES));
}
%end
%end

%ctor {
    @autoreleasepool {
        if (![[[NSBundle mainBundle] bundleIdentifier] isEqualToString:@"com.apple.springboard"]) return;
        if (!NSClassFromString(@"CSCoverSheetViewController")) return;
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),NULL,
            KFNPrefsChanged,KFNChanged,NULL,CFNotificationSuspensionBehaviorDeliverImmediately);
        %init(KFNBlueReferenceGroup);
        if (NSClassFromString(@"SBFLockScreenDateView"))
            %init(KFNNativeDateClockGroup);
        if (NSClassFromString(@"CSProminentTimeView") &&
            NSClassFromString(@"CSProminentDisplayView"))
            %init(KFNIOS16ProminentClockGroup);
    }
}
