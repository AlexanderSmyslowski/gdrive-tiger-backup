#import <Cocoa/Cocoa.h>

#import "IconArtwork.h"

static NSImage *CreateIcon(CGFloat size) {
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(size, size)];
    [image lockFocus];
    NSAffineTransform *transform = [NSAffineTransform transform];
    [transform scaleBy:size / 128.0];
    [transform concat];
    GDTIconDrawModern();
    [image unlockFocus];
    return image;
}

static BOOL WritePNG(NSImage *image, NSString *path) {
    NSInteger pixelWidth = (NSInteger)image.size.width;
    NSInteger pixelHeight = (NSInteger)image.size.height;
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL
                      pixelsWide:pixelWidth
                      pixelsHigh:pixelHeight
                   bitsPerSample:8
                 samplesPerPixel:4
                        hasAlpha:YES
                        isPlanar:NO
                  colorSpaceName:NSCalibratedRGBColorSpace
                     bytesPerRow:0
                    bitsPerPixel:0];
    if (!rep) {
        return NO;
    }

    // lockFocus follows the display's backing scale. Re-rendering into an
    // explicit one-pixel-per-point bitmap keeps actool's required dimensions
    // stable on both Retina and non-Retina build machines.
    rep.size = NSMakeSize(pixelWidth, pixelHeight);
    NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:context];
    [image drawInRect:NSMakeRect(0, 0, pixelWidth, pixelHeight)
             fromRect:NSZeroRect
            operation:NSCompositingOperationCopy
             fraction:1.0];
    [context flushGraphics];
    [NSGraphicsContext restoreGraphicsState];

    NSData *data = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    return [data writeToFile:path atomically:YES];
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc != 2) {
            fprintf(stderr, "usage: IconGenerator <AppIcon.iconset>\n");
            return 64;
        }

        NSString *iconset = [NSString stringWithUTF8String:argv[1]];
        NSFileManager *fileManager = NSFileManager.defaultManager;
        [fileManager createDirectoryAtPath:iconset withIntermediateDirectories:YES attributes:nil error:nil];

        NSDictionary<NSString *, NSNumber *> *icons = @{
            @"icon_16x16.png": @16,
            @"icon_16x16@2x.png": @32,
            @"icon_32x32.png": @32,
            @"icon_32x32@2x.png": @64,
            @"icon_128x128.png": @128,
            @"icon_128x128@2x.png": @256,
            @"icon_256x256.png": @256,
            @"icon_256x256@2x.png": @512,
            @"icon_512x512.png": @512,
            @"icon_512x512@2x.png": @1024
        };

        for (NSString *filename in icons) {
            NSString *path = [iconset stringByAppendingPathComponent:filename];
            if (!WritePNG(CreateIcon(icons[filename].doubleValue), path)) {
                fprintf(stderr, "failed to write %s\n", path.UTF8String);
                return 1;
            }
        }
    }

    return 0;
}
