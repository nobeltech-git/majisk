// Private Control Center interfaces used by CCEdit (checked against iOS 15.5 headers).
#pragma once
#import <UIKit/UIKit.h>

typedef struct { NSUInteger width, height; } CCUILayoutSize;
typedef struct { NSUInteger x, y; } CCUILayoutPoint;
typedef struct { CCUILayoutPoint origin; CCUILayoutSize size; } CCUILayoutRect;

@interface NSValue (CCUILayout)
+ (NSValue *)ccui_valueWithLayoutRect:(CCUILayoutRect)rect;
+ (NSValue *)ccui_valueWithLayoutSize:(CCUILayoutSize)size;
- (CCUILayoutSize)ccui_sizeValue;
@end

@interface CCSModuleMetadata : NSObject
@property (readonly, copy, nonatomic) NSString *moduleIdentifier;
@property (readonly, copy, nonatomic) NSString *associatedBundleIdentifier;
@property (readonly, copy, nonatomic) NSURL *moduleBundleURL;
@end

@interface CCSModuleRepository : NSObject
+ (instancetype)repositoryWithDefaults;
@property (readonly, copy, nonatomic) NSSet<NSString *> *loadableModuleIdentifiers;
- (CCSModuleMetadata *)moduleMetadataForModuleIdentifier:(NSString *)identifier;
@end

@interface CCSModuleSettingsProvider : NSObject
+ (instancetype)sharedProvider;
@property (readonly, copy, nonatomic) NSArray<NSString *> *orderedUserEnabledModuleIdentifiers;
- (void)setAndSaveOrderedUserEnabledModuleIdentifiers:(NSArray<NSString *> *)identifiers;
@end

@interface CCUIModuleSettingsManager : NSObject
- (NSArray<NSString *> *)orderedEnabledModuleIdentifiers;
@end

@interface CCUIControlCenterPositionProvider : NSObject
@property (readonly, nonatomic) CCUILayoutSize layoutSize;
@property (readonly, nonatomic) CCUILayoutSize maximumLayoutSize;
- (CCUILayoutRect)layoutRectForIdentifier:(NSString *)identifier;
@end

@interface CCUIContentModuleContainerView : UIView
@property (readonly, copy, nonatomic) NSString *moduleIdentifier;
@end

@interface CCUILayoutView : UIView
@property (weak, nonatomic) id layoutSource;
- (CGRect)frameForSubview:(UIView *)subview;
- (CGRect)frameForLayoutRect:(CCUILayoutRect)rect;
@end

@interface CCUIModuleCollectionView : CCUILayoutView
@end

@interface CCUIModuleCollectionViewController : UIViewController
- (CCUIControlCenterPositionProvider *)_activePositionProvider;
- (void)_refreshPositionProviders;
- (void)_populateModulesIfNecessary;
- (void)orderedEnabledModuleIdentifiersChangedForSettingsManager:(id)manager;
@end

@interface CCUIModularControlCenterOverlayViewController : UIViewController
@property (nonatomic) NSUInteger presentationState; // 0 dismissed, 1 presenting, 2 presented, 3 dismissing
@property (readonly, nonatomic) UIScrollView *overlayScrollView;
@property (readonly, nonatomic) CCUIModuleCollectionView *overlayModuleCollectionView;
@end

@interface CCUIButtonModuleView : UIControl
@property (nonatomic) NSDirectionalEdgeInsets contentEdgeInsets;
@end

@interface SBLockScreenManager : NSObject
+ (instancetype)sharedInstance;
@property (readonly) BOOL isUILocked;
@end

@interface UIImage (CCEPrivate)
+ (UIImage *)_applicationIconImageForBundleIdentifier:(NSString *)identifier format:(int)format scale:(CGFloat)scale;
@end

// Optional: CCSupport, for modules supplied by providers.
@interface CCSModuleProviderManager : NSObject
+ (instancetype)sharedInstance;
- (BOOL)doesProvideModule:(NSString *)identifier;
- (NSString *)displayNameForModuleIdentifier:(NSString *)identifier;
- (UIImage *)settingsIconForModuleIdentifier:(NSString *)identifier;
@end
