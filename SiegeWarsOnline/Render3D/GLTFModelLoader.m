#import "GLTFModelLoader.h"
#import <GLTFKit2/GLTFKit2.h>

@implementation GLTFLoadedModel
@end

@implementation GLTFModelLoader

+ (void)loadModelAtURL:(NSURL *)url
           completion:(void (^)(GLTFLoadedModel * _Nullable model, NSError * _Nullable error))completion
{
    [GLTFAsset loadAssetWithURL:url
                        options:@{}
                        handler:^(float progress, GLTFAssetStatus status, GLTFAsset * _Nullable asset, NSError * _Nullable error, BOOL *stop) {
        (void)progress;
        (void)stop;
        void (^finishOnMain)(void) = ^{
            if (status == GLTFAssetStatusError || (error != nil && status != GLTFAssetStatusComplete)) {
                completion(nil, error);
                return;
            }
            if (status != GLTFAssetStatusComplete) {
                return;
            }
            if (asset == nil) {
                completion(nil, error);
                return;
            }

            GLTFSCNSceneSource *source = [[GLTFSCNSceneSource alloc] initWithAsset:asset];
            SCNScene *scene = source.defaultScene;
            if (scene == nil) {
                completion(nil, error);
                return;
            }

            GLTFLoadedModel *model = [[GLTFLoadedModel alloc] init];
            SCNNode *root = [SCNNode node];
            for (SCNNode *child in scene.rootNode.childNodes) {
                [root addChildNode:child];
            }
            model.rootNode = root;

            NSMutableDictionary<NSString *, SCNAnimation *> *animations = [NSMutableDictionary dictionary];
            for (GLTFSCNAnimation *animation in source.animations) {
                if (animation.name.length > 0) {
                    animations[animation.name] = animation.animationPlayer.animation;
                }
            }
            model.animations = animations;
            completion(model, nil);
        };

        if (status != GLTFAssetStatusComplete && status != GLTFAssetStatusError && error == nil) {
            return;
        }
        if ([NSThread isMainThread]) {
            finishOnMain();
        } else {
            dispatch_async(dispatch_get_main_queue(), finishOnMain);
        }
    }];
}

@end
