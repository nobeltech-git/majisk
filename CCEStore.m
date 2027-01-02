#import "CCEStore.h"

static NSString *const kPath = @"/var/mobile/Library/Preferences/com.majisk.ccedit.plist";

CCEItemMap *CCEResolve(CCEItemMap *items, NSString *anchor, const CCERect *vacated, int columns, BOOL compact) {
	NSArray<NSString *> *ids = [items.allKeys sortedArrayUsingSelector:@selector(compare:)];
	if (!ids.count) return @{};
	CCERect *rects = malloc(ids.count * sizeof(CCERect));
	for (NSUInteger i = 0; i < ids.count; i++) rects[i] = CCEUnbox(items[ids[i]]);
	NSUInteger index = anchor ? [ids indexOfObject:anchor] : NSNotFound;
	cce_resolve(rects, (int)ids.count, columns, index == NSNotFound ? -1 : (int)index, vacated, compact);
	NSMutableDictionary *result = [NSMutableDictionary dictionaryWithCapacity:ids.count];
	for (NSUInteger i = 0; i < ids.count; i++) result[ids[i]] = CCEBox(rects[i]);
	free(rects);
	return result;
}

// Reads @[a, b] written by us; anything malformed is ignored.
static BOOL ReadPair(id value, int *a, int *b) {
	if (![value isKindOfClass:NSArray.class] || [value count] != 2) return NO;
	for (id n in value) if (![n isKindOfClass:NSNumber.class] || [n intValue] < 0 || [n intValue] > 999) return NO;
	*a = [value[0] intValue];
	*b = [value[1] intValue];
	return YES;
}

@implementation CCEStore {
	NSMutableDictionary<NSString *, NSArray *> *_positions; // @[x, y]
	NSMutableDictionary<NSString *, NSArray *> *_sizes;     // @[w, h], only when different from natural
	NSMutableOrderedSet<NSString *> *_hidden;               // built-in modules Settings can't turn off
	NSMutableDictionary<NSString *, NSValue *> *_natural;
}

+ (instancetype)shared {
	static CCEStore *shared;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ shared = [self new]; });
	return shared;
}

+ (BOOL)isTransient:(NSString *)identifier {
	return [identifier hasPrefix:@"com.apple.replaykit."] && [identifier hasSuffix:@"ConferenceControlCenterModule"];
}

- (instancetype)init {
	if ((self = [super init])) {
		NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile:kPath];
		id positions = saved[@"positions"], sizes = saved[@"sizes"], hidden = saved[@"hidden"];
		_positions = [positions isKindOfClass:NSDictionary.class] ? [positions mutableCopy] : [NSMutableDictionary new];
		_sizes = [sizes isKindOfClass:NSDictionary.class] ? [sizes mutableCopy] : [NSMutableDictionary new];
		_hidden = [NSMutableOrderedSet orderedSetWithArray:[hidden isKindOfClass:NSArray.class] ? hidden : @[]];
		_natural = [NSMutableDictionary new];
	}
	return self;
}

- (void)save {
	NSDictionary *state = @{@"positions": [_positions copy], @"sizes": [_sizes copy], @"hidden": _hidden.array.copy};
	static dispatch_queue_t queue;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ queue = dispatch_queue_create("com.majisk.ccedit.save", DISPATCH_QUEUE_SERIAL); });
	dispatch_async(queue, ^{
		NSError *error;
		if (![state writeToURL:[NSURL fileURLWithPath:kPath] error:&error]) NSLog(@"[CCEdit] Could not save layout: %@", error);
	});
}

#pragma mark Sizes

- (BOOL)customSize:(CCUILayoutSize *)size forIdentifier:(NSString *)identifier {
	int w, h;
	if (self.preview[identifier]) {
		CCERect r = CCEUnbox(self.preview[identifier]);
		w = r.w; h = r.h;
	} else if (!ReadPair(_sizes[identifier], &w, &h)) {
		return NO;
	}
	if (w < 1 || h < 1) return NO;
	*size = (CCUILayoutSize){(NSUInteger)w, (NSUInteger)h};
	return YES;
}

- (CCUILayoutSize)sizeForIdentifier:(NSString *)identifier natural:(CCUILayoutSize)natural {
	_natural[identifier] = CCEBox((CCERect){0, 0, (int)natural.width, (int)natural.height});
	CCUILayoutSize size = natural;
	[self customSize:&size forIdentifier:identifier];
	return size;
}

- (CCUILayoutSize)naturalSizeForIdentifier:(NSString *)identifier {
	CCERect r = CCEUnbox(_natural[identifier]);
	return (CCUILayoutSize){(NSUInteger)r.w, (NSUInteger)r.h};
}

#pragma mark Layout

- (BOOL)hasCustomLayout { return self.preview || _positions.count; }

- (NSDictionary<NSString *, NSValue *> *)layoutRectsForIdentifiers:(NSArray<NSString *> *)identifiers sizes:(NSArray<NSValue *> *)sizes columns:(int)columns layoutSize:(CCUILayoutSize *)layoutSize {
	NSMutableDictionary *items = [NSMutableDictionary new], *transient = [NSMutableDictionary new];
	[identifiers enumerateObjectsUsingBlock:^(NSString *identifier, NSUInteger i, BOOL *stop) {
		CCUILayoutSize size = [sizes[i] ccui_sizeValue];
		CCERect r = {0, CCE_UNPLACED, (int)size.width, (int)size.height};
		if ([CCEStore isTransient:identifier]) { transient[identifier] = CCEBox(r); return; }
		if (self.preview[identifier]) r = CCEUnbox(self.preview[identifier]);
		else ReadPair(self->_positions[identifier], &r.x, &r.y);
		items[identifier] = CCEBox(r);
	}];

	CCEItemMap *top = CCEResolve(transient, nil, NULL, columns, YES);
	CCEItemMap *grid = CCEResolve(items, nil, NULL, columns, self.preview == nil);
	int offset = 0, rows = 0;
	for (NSValue *v in top.allValues) { CCERect r = CCEUnbox(v); offset = MAX(offset, r.y + r.h); }
	_rowOffset = rows = offset;

	NSMutableDictionary *result = [NSMutableDictionary new];
	for (NSString *identifier in identifiers) {
		BOOL isTop = top[identifier] != nil;
		CCERect r = CCEUnbox(isTop ? top[identifier] : grid[identifier]);
		if (!isTop) r.y += offset;
		rows = MAX(rows, r.y + r.h);
		result[identifier] = [NSValue ccui_valueWithLayoutRect:(CCUILayoutRect){{(NSUInteger)r.x, (NSUInteger)r.y}, {(NSUInteger)r.w, (NSUInteger)r.h}}];
	}
	*layoutSize = (CCUILayoutSize){(NSUInteger)columns, (NSUInteger)rows};
	return result;
}

// Keeps landscape, which Control Center packs itself, in the same reading order as the grid.
- (NSArray<NSString *> *)filterAndSort:(NSArray<NSString *> *)identifiers {
	NSMutableArray *visible = [NSMutableArray new];
	for (NSString *identifier in identifiers) if (![_hidden containsObject:identifier]) [visible addObject:identifier];
	if (!_positions.count) return visible;
	return [visible sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSString *a, NSString *b) {
		int ax = 0, ay = 9999, bx = 0, by = 9999;
		ReadPair(self->_positions[a], &ax, &ay);
		ReadPair(self->_positions[b], &bx, &by);
		if (ay != by) return ay < by ? NSOrderedAscending : NSOrderedDescending;
		return ax == bx ? NSOrderedSame : (ax < bx ? NSOrderedAscending : NSOrderedDescending);
	}];
}

- (void)saveItems:(CCEItemMap *)items {
	[items enumerateKeysAndObjectsUsingBlock:^(NSString *identifier, NSValue *value, BOOL *stop) {
		CCERect r = CCEUnbox(value);
		CCUILayoutSize natural = [self naturalSizeForIdentifier:identifier];
		self->_positions[identifier] = @[@(r.x), @(r.y)];
		BOOL isNatural = (int)natural.width == r.w && (int)natural.height == r.h;
		self->_sizes[identifier] = isNatural ? nil : @[@(r.w), @(r.h)];
	}];
	[self save];
}

#pragma mark Modules

- (void)removeModule:(NSString *)identifier {
	_positions[identifier] = nil;
	_sizes[identifier] = nil;
	CCSModuleSettingsProvider *provider = [NSClassFromString(@"CCSModuleSettingsProvider") sharedProvider];
	NSMutableArray *enabled = [provider.orderedUserEnabledModuleIdentifiers mutableCopy];
	if ([enabled containsObject:identifier]) {
		[enabled removeObject:identifier];
		[provider setAndSaveOrderedUserEnabledModuleIdentifiers:enabled];
	} else {
		[_hidden addObject:identifier];
	}
	[self save];
}

- (void)addModule:(NSString *)identifier {
	_positions[identifier] = nil;
	_sizes[identifier] = nil;
	if ([_hidden containsObject:identifier]) {
		[_hidden removeObject:identifier];
	} else {
		CCSModuleSettingsProvider *provider = [NSClassFromString(@"CCSModuleSettingsProvider") sharedProvider];
		NSArray *enabled = provider.orderedUserEnabledModuleIdentifiers ?: @[];
		if (![enabled containsObject:identifier]) [provider setAndSaveOrderedUserEnabledModuleIdentifiers:[enabled arrayByAddingObject:identifier]];
	}
	[self save];
}

- (void)reset {
	[_positions removeAllObjects];
	[_sizes removeAllObjects];
	[_hidden removeAllObjects];
	self.preview = nil;
	[self save];
}
@end
