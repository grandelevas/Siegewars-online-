#import <Foundation/Foundation.h>
#import <SceneKit/SceneKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Objective-C bridge around GLTFKit2 so the iOS target can load the 0.5.17
/// xcframework on Xcode 16.4 without importing its newer Swift module interface.
@interface GLTFLoadedModel : NSObject
@property (nonatomic, strong) SCNNode *rootNode;
@property (nonatomic, copy) NSDictionary<NSString *, SCNAnimation *> *animations;
@end

@interface GLTFModelLoader : NSObject
+ (void)loadModelAtURL:(NSURL *)url
           completion:(void (^)(GLTFLoadedModel * _Nullable model, NSError * _Nullable error))completion;
@end

NS_ASSUME_NONNULL_END
