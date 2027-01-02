#import "CCEModuleInfo.h"
#import "CCEStore.h"

// Built-in modules that never appear in Settings, and so ship without an icon.
static NSDictionary<NSString *, NSString *> *Symbols(void) {
	return @{
		@"com.apple.control-center.ConnectivityModule": @"antenna.radiowaves.left.and.right",
		@"com.apple.mediaremote.controlcenter.nowplaying": @"music.note",
		@"com.apple.mediaremote.controlcenter.audio": @"speaker.wave.3.fill",
		@"com.apple.mediaremote.controlcenter.airplaymirroring": @"rectangle.on.rectangle",
		@"com.apple.control-center.DisplayModule": @"sun.max.fill",
		@"com.apple.control-center.OrientationLockModule": @"lock.rotation",
		@"com.apple.FocusUIModule": @"moon.fill",
	};
}

static CCSModuleRepository *Repository(void) {
	static CCSModuleRepository *repository;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ repository = [NSClassFromString(@"CCSModuleRepository") repositoryWithDefaults]; });
	return repository;
}

static CCSModuleProviderManager *ProviderFor(NSString *identifier) {
	Class cls = NSClassFromString(@"CCSModuleProviderManager");
	CCSModuleProviderManager *manager = [cls respondsToSelector:@selector(sharedInstance)] ? [cls sharedInstance] : nil;
	return [manager doesProvideModule:identifier] ? manager : nil;
}

@implementation CCEModuleInfo {
	CCSModuleMetadata *_metadata;
	UIImage *_icon;
}

+ (instancetype)infoForIdentifier:(NSString *)identifier {
	static NSCache *cache;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ cache = [NSCache new]; });
	CCEModuleInfo *info = [cache objectForKey:identifier];
	if (info) return info;

	CCSModuleMetadata *metadata = [Repository() moduleMetadataForModuleIdentifier:identifier];
	if (!metadata) return nil;
	info = [self new];
	info->_metadata = metadata;
	info->_identifier = [identifier copy];
	NSBundle *bundle = metadata.moduleBundleURL ? [NSBundle bundleWithURL:metadata.moduleBundleURL] : nil;
	NSString *name = [ProviderFor(identifier) displayNameForModuleIdentifier:identifier]
		?: [bundle objectForInfoDictionaryKey:@"CFBundleDisplayName"]
		?: [bundle objectForInfoDictionaryKey:@"CFBundleName"]
		?: identifier.pathExtension;
	info->_name = [name copy];
	[cache setObject:info forKey:identifier];
	return info;
}


- (UIImage *)icon {
	if (_icon) return _icon;
	_icon = [ProviderFor(_identifier) settingsIconForModuleIdentifier:_identifier];
	if (!_icon && Symbols()[_identifier]) _icon = [UIImage systemImageNamed:Symbols()[_identifier]];
	if (!_icon && _metadata.moduleBundleURL) {
		_icon = [UIImage imageNamed:@"SettingsIcon" inBundle:[NSBundle bundleWithURL:_metadata.moduleBundleURL] compatibleWithTraitCollection:nil];
	}
	if (!_icon && _metadata.associatedBundleIdentifier && [UIImage respondsToSelector:@selector(_applicationIconImageForBundleIdentifier:format:scale:)]) {
		_icon = [UIImage _applicationIconImageForBundleIdentifier:_metadata.associatedBundleIdentifier format:0 scale:UIScreen.mainScreen.scale];
	}
	if (!_icon) _icon = [UIImage systemImageNamed:@"switch.2"];
	return _icon;
}

+ (NSArray<CCEModuleInfo *> *)availableExcluding:(NSSet<NSString *> *)excluded {
	NSMutableSet *unusable = [NSMutableSet setWithObject:@"com.apple.TelephonyUtilities.SilenceCallsCCWidget"];
	if (!NSClassFromString(@"CCSModuleProviderManager")) {
		// iOS 15 drops these from the layout again unless CCSupport is installed.
		[unusable addObject:@"com.apple.donotdisturb.DoNotDisturbModule"];
		[unusable addObject:@"com.apple.control-center.CarModeModule"];
	}
	NSMutableArray *result = [NSMutableArray new];
	for (NSString *identifier in Repository().loadableModuleIdentifiers) {
		if ([excluded containsObject:identifier] || [unusable containsObject:identifier] || [CCEStore isTransient:identifier]) continue;
		CCEModuleInfo *info = [self infoForIdentifier:identifier];
		if (info.name.length) [result addObject:info];
	}
	return [result sortedArrayUsingComparator:^NSComparisonResult(CCEModuleInfo *a, CCEModuleInfo *b) {
		return [a.name localizedStandardCompare:b.name];
	}];
}
@end
