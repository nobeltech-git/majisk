#import "CCEModuleInfo.h"

// "Add a Control" sheet. It is a plain view because Control Center doesn't expect presented controllers.
@interface CCEGallery : UIView
@property (nonatomic, copy) void (^onPick)(CCEModuleInfo *module);
@property (nonatomic, copy) void (^onReset)(void);
@property (nonatomic, copy) void (^onClose)(void);
- (instancetype)initWithModules:(NSArray<CCEModuleInfo *> *)modules;
- (void)presentInView:(UIView *)view;
- (void)dismiss;
@end
