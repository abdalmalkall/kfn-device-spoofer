#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>

typedef struct KFNIconGridDimensions {
    unsigned short columns;
    unsigned short rows;
} KFNIconGridDimensions;

@interface UIView (KFNGridMethods)
- (NSString *)iconLocation;
- (BOOL)isEditing;
- (id)icon;
- (NSString *)uniqueIdentifier;
- (NSString *)leafIdentifier;
- (NSString *)nodeIdentifier;
- (NSString *)applicationBundleID;
- (KFNIconGridDimensions)gridSizeForCurrentOrientation;
- (CGRect)iconLayoutRect;
- (NSUInteger)maximumIconCount;
- (CGPoint)originForIcon:(id)icon;
- (CGPoint)originForIconAtIndex:(NSUInteger)index;
@end

static NSString *const KFNGridKey = @"kfnHomeGridEnabled";
static NSString *const KFNGridSlots = @"placements";
static const void *KFNGridEditorKey = &KFNGridEditorKey;
static const void *KFNGridLayoutKey = &KFNGridLayoutKey;
static BOOL KFNGridEnabled;

// Bounded diagnostic snapshot: no icon names, identifiers, or saved placements.
static NSMutableDictionary<NSString *, NSString *> *KFNGridTraceSnapshot;
static BOOL KFNGridTracePending;
static void KFNGridTrace(NSString *key, NSString *value) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ KFNGridTrace(key,value); });
        return;
    }
    if (!KFNGridTraceSnapshot) KFNGridTraceSnapshot = [NSMutableDictionary dictionary];
    if ([KFNGridTraceSnapshot[key] isEqualToString:value]) return;
    KFNGridTraceSnapshot[key] = value;
    if (KFNGridTracePending) return;
    KFNGridTracePending = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.3*NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        KFNGridTracePending = NO;
        CFStringRef domain = CFSTR("com.roboa.ios26spoofer");
        CFPreferencesSetAppValue(CFSTR("kfnGridDiagnosticSnapshot"),
            (__bridge CFDictionaryRef)[KFNGridTraceSnapshot copy],domain);
        CFPreferencesAppSynchronize(domain);
    });
}

static BOOL KFNGridIsRoot(UIView *view) {
    if ([view respondsToSelector:@selector(iconLocation)]) {
        id region = [view iconLocation];
        if ([region isKindOfClass:NSString.class]) return [region hasPrefix:@"SBIconLocationRoot"];
    }
    Class root = NSClassFromString(@"SBRootIconListView");
    return root && [view isKindOfClass:root];
}

static BOOL KFNGridEditing(UIView *list) {
    if ([list respondsToSelector:@selector(isEditing)] && [list isEditing]) return YES;
    Class controller = NSClassFromString(@"SBIconController");
    SEL shared = NSSelectorFromString(@"sharedInstance");
    if (![controller respondsToSelector:shared]) return NO;
    id instance = ((id (*)(id, SEL))objc_msgSend)(controller,shared);
    SEL editing = @selector(isEditing);
    SEL managerSelector = NSSelectorFromString(@"iconManager");
    id manager = [instance respondsToSelector:managerSelector] ?
        ((id (*)(id, SEL))objc_msgSend)(instance,managerSelector) : nil;
    if ([manager respondsToSelector:editing]) return ((BOOL (*)(id, SEL))objc_msgSend)(manager,editing);
    return [instance respondsToSelector:editing] &&
        ((BOOL (*)(id, SEL))objc_msgSend)(instance,editing);
}
static void KFNGridCollect(UIView *node, NSMutableArray<UIView *> *out, NSUInteger depth) {
    if (!depth) return;
    Class iconClass = NSClassFromString(@"SBIconView");
    Class listClass = NSClassFromString(@"SBIconListView");
    for (UIView *v in node.subviews) {
        if (v.hidden || !v.superview) continue;
        if (iconClass && [v isKindOfClass:iconClass]) {
            [out addObject:v];
        } else if (!listClass || ![v isKindOfClass:listClass]) {
            KFNGridCollect(v, out, depth - 1);
        }
    }
}

static id KFNGridIcon(UIView *view) {
    return [view respondsToSelector:@selector(icon)] ? [view icon] : nil;
}
static NSString *KFNGridIdentity(id icon) {
    id result = nil;
    if ([icon respondsToSelector:@selector(uniqueIdentifier)]) result = [icon uniqueIdentifier];
    if (![result isKindOfClass:NSString.class] && [icon respondsToSelector:@selector(leafIdentifier)])
        result = [icon leafIdentifier];
    if (![result isKindOfClass:NSString.class] && [icon respondsToSelector:@selector(applicationBundleID)])
        result = [icon applicationBundleID];
    if (![result isKindOfClass:NSString.class] && [icon respondsToSelector:@selector(nodeIdentifier)])
        result = [icon nodeIdentifier];
    return [result isKindOfClass:NSString.class] && [result length] && [result length] < 512 ? result : nil;
}

static NSUserDefaults *KFNGridStorage(void) {
    static NSUserDefaults *defaults;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        defaults = [[NSUserDefaults alloc] initWithSuiteName:@"com.roboa.ios26spoofer.homegrid"];
    });
    return defaults;
}

static CGPoint KFNGridPoint(UIView *view, UIView *list) {
    return [view.superview convertPoint:view.center toView:list];
}
static void KFNGridMove(UIView *view, UIView *list, CGPoint center) {
    if (view.superview) view.center = [list convertPoint:center toView:view.superview];
}
static CGFloat KFNGridDistance(CGPoint a, CGPoint b) {
    return hypot(a.x-b.x, a.y-b.y);
}

@interface KFNGridEditor : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UIView *list;
@property (nonatomic, strong) UIPanGestureRecognizer *pan;
@property (nonatomic, strong) UITapGestureRecognizer *tap;
@property (nonatomic, weak) UIView *selected;
@property (nonatomic) CGPoint pendingDragCenter;
@property (nonatomic, strong) NSMapTable<UIView *, NSValue *> *nativeCenters;
@property (nonatomic, strong) NSMapTable<UIView *, NSNumber *> *assigned;
@property (nonatomic, copy) NSArray<NSValue *> *slots;
@property (nonatomic, weak) UIView *moving;
@property (nonatomic) CGPoint dragOffset;
- (instancetype)initWithList:(UIView *)list;
- (void)restore;
- (void)apply;
- (void)drag:(UIPanGestureRecognizer *)pan;
- (void)tapGrid:(UITapGestureRecognizer *)tap;
@end

@implementation KFNGridEditor
- (instancetype)initWithList:(UIView *)list {
    if ((self = [super init])) {
        _list = list;
        _nativeCenters = [NSMapTable weakToStrongObjectsMapTable];
        _assigned = [NSMapTable weakToStrongObjectsMapTable];
        _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];
        _pan.minimumNumberOfTouches = 2;
        _pan.maximumNumberOfTouches = 2;
        _pan.delegate = self;
        [list addGestureRecognizer:_pan];
        _tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapGrid:)];
        _tap.delegate = self;
        [list addGestureRecognizer:_tap];
    }
    return self;
}
- (void)restore {
    UIView *list = self.list;
    for (UIView *view in self.nativeCenters.keyEnumerator.allObjects) {
        if (![view isDescendantOfView:list]) continue;
        NSValue *value = [self.nativeCenters objectForKey:view];
        if (value) KFNGridMove(view, list, value.CGPointValue);
    }
    [self.nativeCenters removeAllObjects];
}

- (NSUInteger)nearest:(CGPoint)point {
    NSUInteger result = NSNotFound;
    CGFloat distance = CGFLOAT_MAX;
    for (NSUInteger i = 0; i < self.slots.count; i++) {
        CGFloat d = KFNGridDistance(point, self.slots[i].CGPointValue);
        if (d < distance) { distance = d; result = i; }
    }
    return result;
}

- (void)apply {
    UIView *list = self.list;
    self.slots = @[];
    [self.assigned removeAllObjects];
    BOOL eligible = KFNGridEnabled && KFNGridIsRoot(list) &&
        list.window && list.bounds.size.width < list.bounds.size.height;
    self.pan.enabled = eligible;
    self.tap.enabled = eligible;
    if (!KFNGridEditing(list)) self.selected = nil;
    if (!eligible) {
        KFNGridTrace(@"lifecycle",!KFNGridEnabled ? @"toggle-off" : !KFNGridIsRoot(list) ?
            @"not-root-list" : !list.window ? @"list-not-visible" : @"list-not-portrait");
        return;
    }
    KFNGridTrace(@"lifecycle",@"visible-root-list");
    KFNGridTrace(@"editing",KFNGridEditing(list) ? @"yes" : @"no");

    NSMutableArray<UIView *> *icons = [NSMutableArray array];
    KFNGridCollect(list,icons,5);
    if (!icons.count) { KFNGridTrace(@"layout",@"no-icon-views"); return; }
    NSMutableArray<NSValue *> *slots = [NSMutableArray array];

    // SpringBoardHome's iOS 16 list exposes the current grid and its drawing rect.
    SEL dimsSelector = @selector(gridSizeForCurrentOrientation);
    SEL rectSelector = @selector(iconLayoutRect);
    if ([list methodSignatureForSelector:dimsSelector].methodReturnLength == sizeof(KFNIconGridDimensions) &&
        [list methodSignatureForSelector:rectSelector].methodReturnLength == sizeof(CGRect)) {
        KFNIconGridDimensions dims = [list gridSizeForCurrentOrientation];
        CGRect rect = [list iconLayoutRect];
        if (dims.columns >= 2 && dims.columns <= 8 && dims.rows >= 2 && dims.rows <= 10 &&
            isfinite(rect.origin.x) && isfinite(rect.origin.y) &&
            isfinite(rect.size.width) && isfinite(rect.size.height) &&
            rect.size.width / dims.columns >= 36 && rect.size.height / dims.rows >= 38) {
            CGFloat stepX = rect.size.width / dims.columns, stepY = rect.size.height / dims.rows;
            UIView *firstIcon = icons.firstObject;
            CGPoint native = KFNGridPoint(firstIcon,list);
            CGFloat dx = remainder(native.x - CGRectGetMinX(rect) - stepX/2,stepX);
            CGFloat dy = remainder(native.y - CGRectGetMinY(rect) - stepY/2,stepY);
            for (NSUInteger row = 0; row < dims.rows; row++) {
                for (NSUInteger col = 0; col < dims.columns; col++) {
                    CGPoint p = CGPointMake(CGRectGetMinX(rect)+(col+0.5)*stepX+dx,
                                            CGRectGetMinY(rect)+(row+0.5)*stepY+dy);
                    [slots addObject:[NSValue valueWithCGPoint:p]];
                }
            }
        }
    }

    if (!slots.count && [list respondsToSelector:@selector(maximumIconCount)] &&
        [list respondsToSelector:@selector(originForIcon:)] &&
        [list respondsToSelector:@selector(originForIconAtIndex:)]) {
        NSUInteger legacyCapacity = [list maximumIconCount];
        if (legacyCapacity < 2 || legacyCapacity > 64) { KFNGridTrace(@"layout",@"legacy-capacity"); return; }
        UIView *sample = icons.firstObject;
        id icon = KFNGridIcon(sample);
        if (!icon || !KFNGridIdentity(icon)) { KFNGridTrace(@"layout",@"legacy-no-icon-id"); return; }
        CGPoint center = KFNGridPoint(sample,list);
        CGPoint origin = [list originForIcon:icon];
        CGPoint delta = CGPointMake(center.x-origin.x,center.y-origin.y);
        if (!isfinite(delta.x) || !isfinite(delta.y) || fabs(delta.x) > 72 || fabs(delta.y) > 72) { KFNGridTrace(@"layout",@"legacy-anchor-mismatch"); return; }
        for (NSUInteger i = 0; i < legacyCapacity; i++) {
            CGPoint p = [list originForIconAtIndex:i];
            [slots addObject:[NSValue valueWithCGPoint:CGPointMake(p.x+delta.x,p.y+delta.y)]];
        }
    }
    NSUInteger capacity = slots.count;
    if (capacity < 2 || capacity > 80 || icons.count > capacity) { KFNGridTrace(@"layout",[NSString stringWithFormat:@"grid-capacity %lu / views %lu",(unsigned long)capacity,(unsigned long)icons.count]); return; }
    for (NSUInteger i = 0; i < capacity; i++) {
        CGPoint p = slots[i].CGPointValue;
        if (!isfinite(p.x) || !isfinite(p.y) || !CGRectContainsPoint(list.bounds,p)) { KFNGridTrace(@"layout",@"grid-cell-outside-bounds"); return; }
        for (NSUInteger j = 0; j < i; j++) {
            if (KFNGridDistance(slots[j].CGPointValue,p) < 30) { KFNGridTrace(@"layout",@"overlapping-grid-cells"); return; }
        }
    }
    self.slots = slots;
    // Map to the original grid first, or skip a layout we cannot represent safely.
    NSMapTable<UIView *, NSNumber *> *native = [NSMapTable weakToStrongObjectsMapTable];
    NSMutableIndexSet *nativeUsed = [NSMutableIndexSet indexSet];
    for (UIView *v in icons) {
        id vIcon = KFNGridIcon(v);
        CGSize size = v.bounds.size;
        if (!KFNGridIdentity(vIcon) || size.width > 100 || size.height > 110 ||
            size.width < 30 || size.height < 30) {
            KFNGridTrace(@"layout",!KFNGridIdentity(vIcon) ? @"icon-has-no-identifier" :
                [NSString stringWithFormat:@"unhandled-icon-size %.0f x %.0f",size.width,size.height]);
            self.slots = @[]; return;
        }
        CGPoint p = KFNGridPoint(v,list);
        NSUInteger index = [self nearest:p];
        if (index == NSNotFound || [nativeUsed containsIndex:index] ||
            KFNGridDistance(p, self.slots[index].CGPointValue) > 16) {
            KFNGridTrace(@"layout",index == NSNotFound ? @"cannot-find-cell" :
                [nativeUsed containsIndex:index] ? @"two-icons-map-to-one-cell" :
                [NSString stringWithFormat:@"icon-to-cell mismatch %.1f points",KFNGridDistance(p,self.slots[index].CGPointValue)]);
            self.slots = @[]; return;
        }
        [native setObject:@(index) forKey:v];
        [nativeUsed addIndex:index];
    }
    KFNGridTrace(@"layout",@"grid-ready");
    NSDictionary *saved = [KFNGridStorage() dictionaryForKey:KFNGridSlots];
    NSMutableIndexSet *taken = [NSMutableIndexSet indexSet];
    // Prefer explicit placements, then fit untouched icons around them.
    for (UIView *v in icons) {
        NSNumber *slot = saved[KFNGridIdentity(KFNGridIcon(v))];
        if (![slot isKindOfClass:NSNumber.class]) continue;
        NSUInteger i = slot.unsignedIntegerValue;
        if (i >= capacity || [taken containsIndex:i]) continue;
        [taken addIndex:i];
        [self.assigned setObject:slot forKey:v];
    }
    for (UIView *v in icons) {
        if ([self.assigned objectForKey:v]) continue;
        NSUInteger i = [native objectForKey:v].unsignedIntegerValue;
        if ([taken containsIndex:i]) {
            for (i = 0; i < capacity && [taken containsIndex:i]; i++) {}
        }
        if (i >= capacity) continue;
        [taken addIndex:i];
        [self.assigned setObject:@(i) forKey:v];
    }
    for (UIView *v in icons) {
        NSNumber *slot = [self.assigned objectForKey:v];
        if (!slot) continue;
        [self.nativeCenters setObject:[NSValue valueWithCGPoint:KFNGridPoint(v,list)] forKey:v];
        KFNGridMove(v,list,v == self.moving ? self.pendingDragCenter : self.slots[slot.unsignedIntegerValue].CGPointValue);
    }
}

- (UIView *)iconAt:(CGPoint)point {
    for (UIView *v in self.assigned.keyEnumerator.allObjects) {
        if (v.superview && CGRectContainsPoint([v convertRect:v.bounds toView:self.list],point)) return v;
    }
    return nil;
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if (!self.slots.count || !KFNGridEditing(self.list)) { KFNGridTrace(@"gesture",!self.slots.count ? @"no-validated-grid" : @"edit-mode-not-detected"); return NO; }
    UIView *hit = [self iconAt:[gesture locationInView:self.list]];
    BOOL accepted = hit != nil || (gesture == self.tap && self.selected != nil);
    KFNGridTrace(@"gesture",accepted ? @"accepted" : @"touch-missed-icon");
    return accepted;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    // Do not intercept the system's remove-app badge or other controls.
    for (UIView *v = touch.view; v && v != self.list; v = v.superview) {
        if ([v isKindOfClass:UIControl.class]) { KFNGridTrace(@"touch",@"matched-system-control"); return NO; }
    }
    BOOL accepted = KFNGridEnabled && KFNGridEditing(self.list);
    KFNGridTrace(@"touch",accepted ? @"accepted" : @"editing-not-detected-or-off");
    return accepted;
}
- (BOOL)commitView:(UIView *)view atPoint:(CGPoint)center {
    if (![self.assigned objectForKey:view] || !self.slots.count) { KFNGridTrace(@"drop",@"view-or-grid-missing"); return NO; }
    NSUInteger index = [self nearest:center];
    if (index == NSNotFound || KFNGridDistance(center,self.slots[index].CGPointValue) >= 52) { KFNGridTrace(@"drop",@"outside-grid"); return NO; }
    for (UIView *v in self.assigned.keyEnumerator.allObjects) {
        if (v != view && [self.assigned objectForKey:v].unsignedIntegerValue == index) { KFNGridTrace(@"drop",@"cell-already-occupied"); return NO; }
    }
    NSString *identity = KFNGridIdentity(KFNGridIcon(view));
    if (!identity) { KFNGridTrace(@"drop",@"missing-icon-identifier"); return NO; }
    NSMutableDictionary *saved = [[KFNGridStorage() dictionaryForKey:KFNGridSlots] mutableCopy] ?: [NSMutableDictionary dictionary];
    saved[identity] = @(index);
    [KFNGridStorage() setObject:saved forKey:KFNGridSlots];
    KFNGridTrace(@"drop",@"saved");
    KFNGridMove(view,self.list,self.slots[index].CGPointValue);
    [self.assigned setObject:@(index) forKey:view];
    [self.list setNeedsLayout];
    return YES;
}
- (void)tapGrid:(UITapGestureRecognizer *)tap {
    if (tap.state != UIGestureRecognizerStateEnded || !KFNGridEditing(self.list)) return;
    CGPoint point = [tap locationInView:self.list];
    UIView *hit = [self iconAt:point];
    if (hit) {
        self.selected = self.selected == hit ? nil : hit;
        KFNGridTrace(@"tap",self.selected ? @"selected-icon" : @"deselected-icon");
        if (self.selected) [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
        return;
    }
    if (self.selected && [self commitView:self.selected atPoint:point]) {
        self.selected = nil;
        [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    }
}
- (void)drag:(UIPanGestureRecognizer *)pan {
    UIView *list = self.list;
    CGPoint p = [pan locationInView:list];
    if (pan.state == UIGestureRecognizerStateBegan) {
        self.moving = [self iconAt:p];
        if (self.moving) {
            CGPoint center = KFNGridPoint(self.moving,list);
            self.dragOffset = CGPointMake(center.x-p.x,center.y-p.y);
            self.pendingDragCenter = center;
            self.selected = nil;
        }
        return;
    }
    UIView *moved = self.moving;
    if (!moved) return;
    if (pan.state == UIGestureRecognizerStateChanged) {
        self.pendingDragCenter = CGPointMake(p.x+self.dragOffset.x,p.y+self.dragOffset.y);
        KFNGridMove(moved,list,self.pendingDragCenter);
        return;
    }
    if (pan.state == UIGestureRecognizerStateEnded) {
        CGPoint finalCenter = CGPointMake(p.x+self.dragOffset.x,p.y+self.dragOffset.y);
        [self commitView:moved atPoint:finalCenter];
    }
    self.moving = nil;
    [list setNeedsLayout];
}
@end

static void KFNGridReload(void) {
    CFStringRef domain = CFSTR("com.roboa.ios26spoofer");
    CFPreferencesAppSynchronize(domain);
    KFNGridEnabled = CFPreferencesGetAppBooleanValue((__bridge CFStringRef)KFNGridKey, domain, NULL);
    KFNGridTrace(@"enabled",KFNGridEnabled ? @"yes" : @"no");
}
static void KFNGridDidChange(CFNotificationCenterRef center, void *observer,
                            CFStringRef name, const void *object, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{ KFNGridReload(); });
}

static KFNGridEditor *KFNGridEditorForList(UIView *list) {
    KFNGridEditor *editor = objc_getAssociatedObject(list,KFNGridEditorKey);
    if (!editor && KFNGridEnabled && KFNGridIsRoot(list)) {
        editor = [[KFNGridEditor alloc] initWithList:list];
        objc_setAssociatedObject(list,KFNGridEditorKey,editor,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return editor;
}

%group KFNHomeGridHooks
%hook SBIconListView
- (void)layoutSubviews {
    UIView *list = (UIView *)self;
    if (objc_getAssociatedObject(list,KFNGridLayoutKey)) { %orig; return; }
    objc_setAssociatedObject(list,KFNGridLayoutKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [KFNGridEditorForList(list) restore];
    %orig;
    [KFNGridEditorForList(list) apply];
    objc_setAssociatedObject(list,KFNGridLayoutKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
- (void)layoutIconsIfNeeded {
    UIView *list = (UIView *)self;
    if (objc_getAssociatedObject(list,KFNGridLayoutKey)) { %orig; return; }
    objc_setAssociatedObject(list,KFNGridLayoutKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [KFNGridEditorForList(list) restore];
    %orig;
    [KFNGridEditorForList(list) apply];
    objc_setAssociatedObject(list,KFNGridLayoutKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
%end
%end

%ctor {
    @autoreleasepool {
        if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
        KFNGridTrace(@"build",@"grid2-diag1");
        if (NSProcessInfo.processInfo.operatingSystemVersion.majorVersion != 16) { KFNGridTrace(@"hook",@"unsupported-os"); return; }
        if (!NSClassFromString(@"SBIconListView")) { KFNGridTrace(@"hook",@"list-class-not-loaded-in-constructor"); return; }
        KFNGridTrace(@"hook",@"initialized");
        KFNGridReload();
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
            KFNGridDidChange, CFSTR("com.roboa.ios26spoofer/preferences.changed"),
            NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        %init(KFNHomeGridHooks);
    }
}
