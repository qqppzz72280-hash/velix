#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static const NSInteger kVXLogo = 0x5601, kVXBright = 0x5602, kVXVolume = 0x5603;
static char kVXTop, kVXBottom, kVXLeft, kVXRight, kVXTapped;

/* يستبدل دالة موجودة أو موروثة دون التأثير على الكلاس الأب */
static void VXHook(Class c, SEL sel, id (^make)(IMP orig)) {
    if (!c) return;
    Method m = class_getInstanceMethod(c, sel);
    if (!m) return;
    IMP imp = imp_implementationWithBlock(make(method_getImplementation(m)));
    if (!class_addMethod(c, sel, imp, method_getTypeEncoding(m)))
        method_setImplementation(class_getInstanceMethod(c, sel), imp);
}

static id VXGet(id obj, NSString *key) {
    @try { return [obj valueForKey:key]; } @catch (NSException *e) { return nil; }
}

static UIColor *VXPurple(CGFloat a) {
    return [UIColor colorWithRed:0.42 green:0.10 blue:0.78 alpha:a];
}

static void VXAddLogo(UIView *host, CGRect frame) {
    UIImageView *v = (UIImageView *)[host viewWithTag:kVXLogo];
    if (!v) {
        v = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"velix_logo"]];
        v.tag = kVXLogo;
        v.contentMode = UIViewContentModeScaleAspectFit;
        v.userInteractionEnabled = NO;
        [host addSubview:v];
    }
    v.frame = frame;
    [host bringSubviewToFront:v];
}

/* ---------- المشغل ---------- */

static CAGradientLayer *VXGradient(UIView *host, const void *key, CGPoint from, CGPoint to) {
    CAGradientLayer *g = objc_getAssociatedObject(host, key);
    if (!g) {
        g = [CAGradientLayer layer];
        g.colors = @[(id)VXPurple(0.75).CGColor, (id)VXPurple(0.0).CGColor];
        g.startPoint = from;
        g.endPoint = to;
        [host.layer insertSublayer:g atIndex:0];
        objc_setAssociatedObject(host, key, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return g;
}

@interface VXActions : NSObject <UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@property (nonatomic, weak) UIView *profile;
+ (instancetype)shared;
@end

static UIButton *VXPlayerButton(UIView *host, NSInteger tag, NSString *icon, SEL action) {
    UIButton *b = (UIButton *)[host viewWithTag:tag];
    if (!b) {
        b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.tag = tag;
        b.tintColor = UIColor.whiteColor;
        b.backgroundColor = VXPurple(0.6);
        b.layer.cornerRadius = 22;
        if (@available(iOS 13.0, *)) {
            [b setImage:[UIImage systemImageNamed:icon] forState:UIControlStateNormal];
        }
        [b addTarget:[VXActions shared] action:action forControlEvents:UIControlEventTouchUpInside];
        [host addSubview:b];
    }
    return b;
}

static void VXLayoutPlayer(UIView *view) {
    CGFloat w = view.bounds.size.width, h = view.bounds.size.height;
    if (w < 1 || h < 1) return;

    UIView *top = VXGet(view, @"topToolView");
    UIView *bottom = VXGet(view, @"bottomToolView");

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (top) {
        top.layer.contents = nil;
        top.backgroundColor = UIColor.clearColor;
        VXGradient(top, &kVXTop, CGPointMake(0.5, 0), CGPointMake(0.5, 1)).frame =
            CGRectMake(0, 0, top.bounds.size.width, top.bounds.size.height / 2);
    }
    if (bottom) {
        bottom.layer.contents = nil;
        bottom.backgroundColor = UIColor.clearColor;
        CGFloat bh = bottom.bounds.size.height;
        VXGradient(bottom, &kVXBottom, CGPointMake(0.5, 1), CGPointMake(0.5, 0)).frame =
            CGRectMake(0, bh / 2, bottom.bounds.size.width, bh / 2);
    }
    VXGradient(view, &kVXLeft, CGPointMake(0, 0.5), CGPointMake(1, 0.5)).frame = CGRectMake(0, 0, 60, h);
    VXGradient(view, &kVXRight, CGPointMake(1, 0.5), CGPointMake(0, 0.5)).frame = CGRectMake(w - 60, 0, 60, h);
    [CATransaction commit];

    UIButton *light = VXPlayerButton(view, kVXBright, @"sun.min.fill", @selector(dimScreen));
    UIButton *sound = VXPlayerButton(view, kVXVolume, @"speaker.wave.1.fill", @selector(lowerVolume:));
    light.frame = CGRectMake(w - 100, h / 2 - 52, 44, 44);
    sound.frame = CGRectMake(w - 100, h / 2 + 8, 44, 44);
}

static void VXSetPlayerUIVisible(UIView *view, BOOL visible) {
    [view viewWithTag:kVXBright].hidden = !visible;
    [view viewWithTag:kVXVolume].hidden = !visible;
    CAGradientLayer *l = objc_getAssociatedObject(view, &kVXLeft);
    CAGradientLayer *r = objc_getAssociatedObject(view, &kVXRight);
    l.hidden = !visible;
    r.hidden = !visible;
}

/* ---------- الملف الشخصي ---------- */

static void VXApplyProfile(UIView *view) {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    NSString *name = [d objectForKey:@"velix.name"];
    NSData *data = [d objectForKey:@"velix.avatar"];
    UILabel *label = VXGet(view, @"nameLabel");
    UIImageView *avatar = VXGet(view, @"avatarView");
    if (name.length) label.text = name;
    if (data) {
        avatar.image = [UIImage imageWithData:data];
        avatar.contentMode = UIViewContentModeScaleAspectFill;
        avatar.clipsToBounds = YES;
    }
    for (UIView *v in @[avatar ?: (id)NSNull.null, label ?: (id)NSNull.null]) {
        if (![v isKindOfClass:UIView.class] || objc_getAssociatedObject(v, &kVXTapped)) continue;
        v.userInteractionEnabled = YES;
        VXActions *a = [VXActions shared];
        [v addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:a action:@selector(editProfile:)]];
        objc_setAssociatedObject(v, &kVXTapped, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static UIViewController *VXController(UIView *v) {
    UIResponder *r = v;
    while (r && ![r isKindOfClass:UIViewController.class]) r = r.nextResponder;
    return (UIViewController *)r;
}

@implementation VXActions
+ (instancetype)shared {
    static VXActions *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [VXActions new]; });
    return s;
}
- (void)dimScreen {
    CGFloat v = UIScreen.mainScreen.brightness - 0.2;
    UIScreen.mainScreen.brightness = v < 0.05 ? 1.0 : v;
}
- (void)lowerVolume:(UIButton *)sender {
    id manager = VXGet(VXGet(sender.superview, @"player"), @"currentPlayerManager");
    NSNumber *cur = VXGet(manager, @"volume");
    if (!cur) return;
    float v = cur.floatValue - 0.25f;
    if (v < 0) v = 1.0f;
    @try { [manager setValue:@(v) forKey:@"volume"]; } @catch (NSException *e) {}
}
- (void)editProfile:(UITapGestureRecognizer *)g {
    UIView *view = g.view;
    while (view && ![view isKindOfClass:NSClassFromString(@"KTUniversalView")]) view = view.superview;
    UIViewController *vc = VXController(view);
    if (!vc) return;
    self.profile = view;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"الملف الشخصي" message:nil
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f) {
        f.placeholder = @"اسمك";
        f.text = [NSUserDefaults.standardUserDefaults objectForKey:@"velix.name"];
    }];
    __weak UIAlertController *wa = a;
    __weak UIViewController *wvc = vc;
    [a addAction:[UIAlertAction actionWithTitle:@"حفظ الاسم" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *n = [wa.textFields.firstObject.text
                       stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!n.length) return;
        [NSUserDefaults.standardUserDefaults setObject:n forKey:@"velix.name"];
        VXApplyProfile(self.profile);
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"اختيار صورة" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        UIImagePickerController *p = [UIImagePickerController new];
        p.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
        p.allowsEditing = YES;
        p.delegate = self;
        [wvc presentViewController:p animated:YES completion:nil];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"إلغاء" style:UIAlertActionStyleCancel handler:nil]];
    [vc presentViewController:a animated:YES completion:nil];
}
- (void)imagePickerController:(UIImagePickerController *)p didFinishPickingMediaWithInfo:(NSDictionary *)info {
    UIImage *img = info[UIImagePickerControllerEditedImage] ?: info[UIImagePickerControllerOriginalImage];
    if (img) {
        CGSize size = CGSizeMake(300, 300);
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:size];
        NSData *data = [r JPEGDataWithCompressionQuality:0.85 actions:^(UIGraphicsImageRendererContext *c) {
            [img drawInRect:CGRectMake(0, 0, size.width, size.height)];
        }];
        [NSUserDefaults.standardUserDefaults setObject:data forKey:@"velix.avatar"];
        VXApplyProfile(self.profile);
    }
    [p dismissViewControllerAnimated:YES completion:nil];
}
- (void)imagePickerControllerDidCancel:(UIImagePickerController *)p {
    [p dismissViewControllerAnimated:YES completion:nil];
}
@end

/* ---------- اسم المسلسل لقاعدة التوقيت ---------- */

static NSString *VXCleanQuery(NSString *url) {
    NSString *prefix = @"https://api.tvmaze.com/search/shows?q=";
    if (![url hasPrefix:prefix]) return url;
    NSString *q = [url substringFromIndex:prefix.length].stringByRemovingPercentEncoding;
    if (!q) return url;
    NSString *clean = [q stringByFoldingWithOptions:NSDiacriticInsensitiveSearch
                                             locale:[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]];
    clean = [clean stringByReplacingOccurrencesOfString:@"ı" withString:@"i"];
    NSString *latin = [clean stringByReplacingOccurrencesOfString:@"[\\x{0600}-\\x{06FF}]+" withString:@""
                        options:NSRegularExpressionSearch range:NSMakeRange(0, clean.length)];
    latin = [latin stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (latin.length > 1) clean = latin;
    NSString *enc = [clean stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet];
    return enc ? [prefix stringByAppendingString:enc] : url;
}

/* ---------- التركيب ---------- */

static void VXPoster(NSString *cls, NSString *imageKey) {
    SEL sel = @selector(layoutSubviews);
    VXHook(NSClassFromString(cls), sel, ^id(IMP orig) {
        return ^(UIView *self) {
            ((void (*)(id, SEL))orig)(self, sel);
            UIView *img = VXGet(self, imageKey);
            if (img.bounds.size.width > 40)
                VXAddLogo(img, CGRectMake(4, img.bounds.size.height - 18, 46, 15));
        };
    });
}

__attribute__((constructor)) static void VXInit(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        Class player = NSClassFromString(@"ZFLandScapeControlView");
        SEL layout = @selector(layoutSubviews);
        VXHook(player, layout, ^id(IMP orig) {
            return ^(UIView *self) {
                ((void (*)(id, SEL))orig)(self, layout);
                VXLayoutPlayer(self);
            };
        });
        NSDictionary *states = @{@"showControlView": @YES, @"hideControlView": @NO};
        for (NSString *name in states) {
            SEL sel = NSSelectorFromString(name);
            BOOL visible = [states[name] boolValue];
            VXHook(player, sel, ^id(IMP orig) {
                return ^(UIView *self) {
                    ((void (*)(id, SEL))orig)(self, sel);
                    VXSetPlayerUIVisible(self, visible);
                };
            });
        }

        VXHook(NSClassFromString(@"KTUniversalView"), layout, ^id(IMP orig) {
            return ^(UIView *self) {
                ((void (*)(id, SEL))orig)(self, layout);
                VXApplyProfile(self);
            };
        });

        VXPoster(@"KTHomeCoverCollectionViewCell", @"imageView");
        VXPoster(@"KTHomeGroupCollectionCell", @"imageView1");
        VXPoster(@"KTHomeMovieCollectionCell", @"imageView1");
        VXPoster(@"KTHomeDetailCollectionViewCell", @"imageView");

        VXHook(NSClassFromString(@"KTHomeContentHeaderView"), layout, ^id(IMP orig) {
            return ^(UIView *self) {
                ((void (*)(id, SEL))orig)(self, layout);
                UIView *search = VXGet(self, @"sView");
                if (!search || search.superview != self) return;
                CGRect f = search.frame;
                if (f.origin.x < 100) {
                    CGFloat right = CGRectGetMaxX(f);
                    f.origin.x = 108;
                    f.size.width = right - 108;
                    search.frame = f;
                }
                VXAddLogo(self, CGRectMake(12, CGRectGetMidY(f) - 15, 90, 30));
            };
        });

        SEL setText = @selector(setText:);
        VXHook(UILabel.class, setText, ^id(IMP orig) {
            return ^(UILabel *self, NSString *t) {
                if ([t isKindOfClass:NSString.class])
                    t = [t stringByReplacingOccurrencesOfString:@"HiTV" withString:@"VELIX"
                            options:NSCaseInsensitiveSearch range:NSMakeRange(0, t.length)];
                ((void (*)(id, SEL, NSString *))orig)(self, setText, t);
            };
        });

        SEL urlSel = @selector(URLWithString:);
        VXHook(object_getClass(NSURL.class), urlSel, ^id(IMP orig) {
            return ^id(Class self, NSString *s) {
                if ([s isKindOfClass:NSString.class]) s = VXCleanQuery(s);
                return ((id (*)(id, SEL, NSString *))orig)(self, urlSel, s);
            };
        });
    });
}
