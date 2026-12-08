#import <Flutter/Flutter.h>

@interface EchoAmbientAudio : NSObject <FlutterStreamHandler>
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar;
@end
