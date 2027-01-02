#import "CCEPrivate.h"
#import "CCELayout.h"

// An item map is a dictionary of module identifier -> boxed CCERect.
typedef NSDictionary<NSString *, NSValue *> CCEItemMap;

static inline NSValue *CCEBox(CCERect r) { return [NSValue valueWithBytes:&r objCType:@encode(CCERect)]; }
static inline CCERect CCEUnbox(NSValue *v) { CCERect r = {0, 0, 1, 1}; if (v) [v getValue:&r size:sizeof(r)]; return r; }

// The user's layout, persisted to /var/mobile/Library/Preferences. Main thread only.
@interface CCEStore : NSObject
+ (instancetype)shared;

// Call indicators (mic mode, video effects). They come and go by themselves, so they always sit on top
// and never take part in editing.
+ (BOOL)isTransient:(NSString *)identifier;

@property (nonatomic, copy) CCEItemMap *preview; // shown in place of the saved layout during a drag
@property (nonatomic, readonly) int rowOffset;   // rows taken up by transient modules

- (CCUILayoutSize)sizeForIdentifier:(NSString *)identifier natural:(CCUILayoutSize)natural; // remembers `natural`
- (BOOL)customSize:(CCUILayoutSize *)size forIdentifier:(NSString *)identifier;
- (CCUILayoutSize)naturalSizeForIdentifier:(NSString *)identifier;

- (BOOL)hasCustomLayout;
- (NSDictionary<NSString *, NSValue *> *)layoutRectsForIdentifiers:(NSArray<NSString *> *)identifiers sizes:(NSArray<NSValue *> *)sizes columns:(int)columns layoutSize:(CCUILayoutSize *)layoutSize;
- (NSArray<NSString *> *)filterAndSort:(NSArray<NSString *> *)identifiers;

- (void)saveItems:(CCEItemMap *)items;
- (void)removeModule:(NSString *)identifier;
- (void)addModule:(NSString *)identifier;
- (void)reset;
@end

CCEItemMap *CCEResolve(CCEItemMap *items, NSString *anchor, const CCERect *vacated, int columns, BOOL compact);
