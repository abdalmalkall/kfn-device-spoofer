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


// Re-map native cell indexes only for original, single-cell home-screen icons.
// Widgets, external drags, and non-root pages retain stock behavior.
@interface NSObject (KFNNativeGrid)
- (NSArray *)icons;
- (id)model;
- (KFNIconGridDimensions)gridSize;
- (NSUInteger)iconIndexForGridCellIndex:(NSUInteger)cell;
- (void)setIconIndex:(NSUInteger)index forGridCellIndex:(NSUInteger)cell;
- (void)setGridCellIndex:(NSUInteger)cell forIconIndex:(NSUInteger)index;
- (void)clearAllIconAndGridCellIndexes;
@end

static NSString *const KFNNativeSlots = @"nativePortraitSlots";
static const void *KFNRootListKey = &KFNRootListKey;
static const NSUInteger KFNEmpty = NSUIntegerMax;

@interface KFNNativePage : NSObject
@property (nonatomic, weak) UIView *view;
@property (nonatomic, copy) NSArray<NSString *> *identityAtCell;
@property (nonatomic) KFNIconGridDimensions size;
@end
@implementation KFNNativePage
@end

static KFNNativePage *KFNPage(id model) {
    return model ? objc_getAssociatedObject(model, KFNRootListKey) : nil;
}
static BOOL KFNPortrait(UIView *list) {
    return list.window.windowScene.interfaceOrientation == UIInterfaceOrientationPortrait;
}
static id KFNModel(UIView *list) {
    return [list respondsToSelector:@selector(model)] ? [list model] : nil;
}
static void KFNRegisterList(UIView *list) {
    if (!KFNGridIsRoot(list)) return;
    id model = KFNModel(list);
    if (!model) return;
    KFNNativePage *page = KFNPage(model);
    if (!page) {
        page = [KFNNativePage new];
        objc_setAssociatedObject(model, KFNRootListKey, page, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    page.view = list;
}

static void KFNNativeRemap(id model, id info, KFNIconGridDimensions size) {
    KFNNativePage *page = KFNPage(model);
    UIView *list = page.view;
    if (!KFNGridEnabled || !list || !KFNPortrait(list)) return;
    page.identityAtCell = nil;
    if (!info || ![model respondsToSelector:@selector(icons)] ||
        ![info respondsToSelector:@selector(gridSize)] ||
        ![info respondsToSelector:@selector(iconIndexForGridCellIndex:)] ||
        ![info respondsToSelector:@selector(clearAllIconAndGridCellIndexes)] ||
        ![info respondsToSelector:@selector(setGridCellIndex:forIconIndex:)] ||
        ![info respondsToSelector:@selector(setIconIndex:forGridCellIndex:)]) {
        KFNGridTrace(@"layout", @"native-grid-api-missing");
        return;
    }
    KFNIconGridDimensions actual = [info gridSize];
    if (size.columns != actual.columns || size.rows != actual.rows ||
        size.columns < 2 || size.columns > 8 || size.rows < 2 || size.rows > 10) return;
    NSUInteger count = (NSUInteger)size.columns * size.rows;
    NSArray *icons = [model icons];
    if (icons.count > count || !icons.count) return;
    NSMutableArray<NSNumber *> *base = [NSMutableArray arrayWithCapacity:count];
    NSMutableArray<NSString *> *names = [NSMutableArray arrayWithCapacity:icons.count];
    NSMutableSet *unique = [NSMutableSet set];
    Class placeholder = NSClassFromString(@"SBPlaceholderIcon");
    for (id icon in icons) {
        NSString *identity = KFNGridIdentity(icon);
        if (!identity || (placeholder && [icon isKindOfClass:placeholder]) ||
            [unique containsObject:identity]) return;
        [names addObject:identity];
        [unique addObject:identity];
    }
    NSMutableIndexSet *seen = [NSMutableIndexSet indexSet];
    for (NSUInteger cell = 0; cell < count; cell++) {
        NSUInteger index = [info iconIndexForGridCellIndex:cell];
        if (index >= icons.count) { [base addObject:@(KFNEmpty)]; continue; }
        if ([seen containsIndex:index]) {
            KFNGridTrace(@"layout", @"native-skipped-multi-cell");
            return;
        }
        [seen addIndex:index];
        [base addObject:@(index)];
    }
    if (seen.count != icons.count) return;

    NSMutableArray<NSNumber *> *map = [base mutableCopy];
    NSDictionary *saved = [KFNGridStorage() dictionaryForKey:KFNNativeSlots];
    for (NSUInteger original = 0; original < count; original++) {
        NSUInteger index = base[original].unsignedIntegerValue;
        if (index == KFNEmpty) continue;
        NSNumber *wanted = saved[names[index]];
        if (![wanted isKindOfClass:NSNumber.class]) continue;
        NSUInteger cell = wanted.unsignedIntegerValue;
        if (cell >= count || cell == original || map[cell].unsignedIntegerValue != KFNEmpty) continue;
        map[original] = @(KFNEmpty);
        map[cell] = @(index);
    }
    if (![map isEqualToArray:base]) {
        [info clearAllIconAndGridCellIndexes];
        for (NSUInteger cell = 0; cell < count; cell++) {
            NSUInteger index = map[cell].unsignedIntegerValue;
            if (index == KFNEmpty) continue;
            [info setIconIndex:index forGridCellIndex:cell];
            [info setGridCellIndex:cell forIconIndex:index];
        }
    }
    NSMutableArray<NSString *> *identities = [NSMutableArray arrayWithCapacity:count];
    for (NSNumber *index in map)
        [identities addObject:index.unsignedIntegerValue == KFNEmpty ? @"" : names[index.unsignedIntegerValue]];
    page.size = size;
    page.identityAtCell = identities;
    KFNGridTrace(@"layout", @"native-grid-ready");
}

static __weak UIView *KFNDragList;
static NSString *KFNDragIdentity;
static NSArray<NSString *> *KFNDragCells;
static KFNIconGridDimensions KFNDragSize;
static NSUInteger KFNDropCell = NSUIntegerMax;

static UIView *KFNListContaining(UIView *iconView) {
    Class cls = NSClassFromString(@"SBIconListView");
    for (UIView *view = iconView.superview; view; view = view.superview)
        if ([view isKindOfClass:cls]) return KFNGridIsRoot(view) ? view : nil;
    return nil;
}
static void KFNClearDrag(void) {
    KFNDragList = nil;
    KFNDragIdentity = nil;
    KFNDragCells = nil;
    KFNDropCell = KFNEmpty;
}
static NSUInteger KFNCellAtPoint(UIView *list, CGPoint point, KFNIconGridDimensions size) {
    if (!size.columns || !size.rows || ![list respondsToSelector:@selector(iconLayoutRect)]) return KFNEmpty;
    CGRect rect = [list iconLayoutRect];
    if (CGRectIsEmpty(rect) || !CGRectContainsPoint(rect, point)) return KFNEmpty;
    NSUInteger col = (NSUInteger)((point.x - CGRectGetMinX(rect)) / CGRectGetWidth(rect) * size.columns);
    NSUInteger row = (NSUInteger)((point.y - CGRectGetMinY(rect)) / CGRectGetHeight(rect) * size.rows);
    if (col >= size.columns || row >= size.rows) return KFNEmpty;
    return row * size.columns + col;
}

%group KFNHomeGridHooks
%hook SBIconListView
- (void)layoutSubviews {
    KFNRegisterList((UIView *)self);
    %orig;
}
- (void)layoutIconsIfNeeded {
    KFNRegisterList((UIView *)self);
    %orig;
}
%end
%hook SBIconListModel
- (id)gridCellInfoForGridSize:(KFNIconGridDimensions)size options:(NSUInteger)options {
    id info = %orig;
    if ([NSThread isMainThread]) KFNNativeRemap(self, info, size);
    return info;
}
%end
%hook SBIconController
- (BOOL)iconManager:(id)manager canAcceptDropInSession:(id<UIDropSession>)session inIconListView:(UIView *)list {
    BOOL allowed = %orig;
    if (KFNDragIdentity) {
        KFNDropCell = KFNEmpty;
        if (allowed && KFNDragList == list && session.items.count == 1) {
            NSUInteger cell = KFNCellAtPoint(list, [session locationInView:list], KFNDragSize);
            if (cell < KFNDragCells.count && !KFNDragCells[cell].length) {
                KFNDropCell = cell;
                KFNGridTrace(@"drag", @"native-empty-cell-captured");
            }
        }
    }
    return allowed;
}
%end
%hook SBIconView
- (void)dragInteraction:(UIDragInteraction *)interaction sessionWillBegin:(id<UIDragSession>)session {
    KFNClearDrag();
    if (KFNGridEnabled && session.items.count == 1) {
        UIView *view = (UIView *)self;
        UIView *list = KFNListContaining(view);
        KFNNativePage *page = KFNPage(KFNModel(list));
        NSString *identity = KFNGridIdentity(KFNGridIcon(view));
        if (list && KFNPortrait(list) && identity && [page.identityAtCell containsObject:identity]) {
            KFNDragList = list;
            KFNDragIdentity = identity;
            KFNDragCells = [page.identityAtCell copy];
            KFNDragSize = page.size;
            KFNGridTrace(@"drag", @"native-start");
        }
    }
    %orig;
}
- (void)dragInteraction:(UIDragInteraction *)interaction session:(id<UIDragSession>)session willEndWithOperation:(UIDropOperation)operation {
    UIView *list = KFNDragList;
    id model = KFNModel(list);
    NSString *identity = KFNDragIdentity;
    BOOL canCommit = KFNGridEnabled && operation == UIDropOperationMove &&
        list && KFNPortrait(list) && session.items.count == 1;
    NSUInteger cell = canCommit ? KFNDropCell : KFNEmpty;
    BOOL isEmpty = cell < KFNDragCells.count && !KFNDragCells[cell].length;
    KFNClearDrag();
    %orig;
    if (!identity || !isEmpty || !model) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!KFNGridEnabled || KFNModel(list) != model || !KFNPortrait(list)) return;
        NSArray *icons = [model respondsToSelector:@selector(icons)] ? [model icons] : nil;
        BOOL present = NO;
        for (id icon in icons)
            if ([identity isEqualToString:KFNGridIdentity(icon)]) { present = YES; break; }
        if (!present) return;
        NSMutableDictionary *slots = [[KFNGridStorage() dictionaryForKey:KFNNativeSlots] mutableCopy] ?: [NSMutableDictionary dictionary];
        slots[identity] = @(cell);
        [KFNGridStorage() setObject:slots forKey:KFNNativeSlots];
        KFNGridTrace(@"drop", @"native-slot-saved");
        [list setNeedsLayout];
    });
}
%end
%end

%ctor {
    @autoreleasepool {
        if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
        KFNGridTrace(@"build",@"grid3-drop-capture");
        if (NSProcessInfo.processInfo.operatingSystemVersion.majorVersion != 16) { KFNGridTrace(@"hook",@"unsupported-os"); return; }
        if (!NSClassFromString(@"SBIconListView") || !NSClassFromString(@"SBIconListModel") ||
            !NSClassFromString(@"SBIconView") || !NSClassFromString(@"SBIconController")) { KFNGridTrace(@"hook",@"list-class-not-loaded-in-constructor"); return; }
        KFNGridTrace(@"hook",@"initialized");
        KFNGridReload();
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
            KFNGridDidChange, CFSTR("com.roboa.ios26spoofer/preferences.changed"),
            NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        %init(KFNHomeGridHooks);
    }
}
