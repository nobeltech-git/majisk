#import "CCEPrivate.h"

// Name and icon of a module, loaded or not.
@interface CCEModuleInfo : NSObject
@property (nonatomic, copy, readonly) NSString *identifier, *name;
@property (nonatomic, readonly) UIImage *icon;
+ (instancetype)infoForIdentifier:(NSString *)identifier; // nil if the module doesn't exist on this device
+ (NSArray<CCEModuleInfo *> *)availableExcluding:(NSSet<NSString *> *)identifiers;
@end
