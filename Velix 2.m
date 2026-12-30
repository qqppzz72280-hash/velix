#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <math.h>

static const NSInteger kVXLogo = 0x5601, kVXEdit = 0x5604;
static char kVXTop, kVXBottom, kVXName, kVXAvatar;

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

@interface VXActions : NSObject <UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@property (nonatomic, weak) UIView *profile;
+ (instancetype)shared;
@end

/* تعتيم أسود خفيف خلف أزرار المشغل بدل الإضاءة البنفسجية */
static void VXShade(UIView *bar, const void *key, BOOL isTop) {
    if (!bar) return;
    bar.layer.contents = nil;
    bar.backgroundColor = UIColor.clearColor;
    CAGradientLayer *g = objc_getAssociatedObject(bar, key);
    if (!g) {
        g = [CAGradientLayer layer];
        g.colors = @[(id)[UIColor colorWithWhite:0 alpha:0.55].CGColor, (id)UIColor.clearColor.CGColor];
        g.startPoint = CGPointMake(0.5, isTop ? 0 : 1);
        g.endPoint = CGPointMake(0.5, isTop ? 1 : 0);
        [bar.layer insertSublayer:g atIndex:0];
        objc_setAssociatedObject(bar, key, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    g.frame = bar.bounds;
}

static void VXLayoutPlayer(UIView *view) {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    VXShade(VXGet(view, @"topToolView"), &kVXTop, YES);
    VXShade(VXGet(view, @"bottomToolView"), &kVXBottom, NO);
    [CATransaction commit];
}

/* ---------- الملف الشخصي ---------- */

static void VXEachView(UIView *root, void (^block)(UIView *v)) {
    block(root);
    for (UIView *child in root.subviews) VXEachView(child, block);
}

/* الاسم والصورة المعروضين فعلياً ترسمهم إضافة أخرى، لذلك نبحث عنهم داخل الصفحة كلها */
static void VXApplyProfile(UIView *root) {
    if (!root) return;
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    NSString *name = [d objectForKey:@"velix.name"];
    NSData *data = [d objectForKey:@"velix.avatar"];
    UIImage *photo = data ? [UIImage imageWithData:data] : nil;
    VXEachView(root, ^(UIView *v) {
        if ([v isKindOfClass:UILabel.class]) {
            UILabel *label = (UILabel *)v;
            BOOL mine = objc_getAssociatedObject(label, &kVXName) || [label.text containsString:@"TOJI"];
            if (!mine) return;
            objc_setAssociatedObject(label, &kVXName, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            NSString *want = name ?: @"مستخدم VELIX";
            if (![label.text isEqualToString:want]) label.text = want;
        } else if ([v isKindOfClass:UIImageView.class]) {
            CGFloat w = v.bounds.size.width, h = v.bounds.size.height;
            BOOL round = w >= 60 && w <= 180 && fabs(w - h) < 2 && v.layer.cornerRadius >= w / 2 - 3;
            if (!round) return;
            objc_setAssociatedObject(v, &kVXAvatar, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            v.contentMode = UIViewContentModeScaleAspectFill;
            v.clipsToBounds = YES;
            if (photo) ((UIImageView *)v).image = photo;
        }
    });
}

static void VXShowEditButton(UIViewController *vc) {
    UIView *root = vc.view;
    UIButton *b = (UIButton *)[root viewWithTag:kVXEdit];
    if (!b) {
        b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.tag = kVXEdit;
        b.backgroundColor = [UIColor colorWithRed:0.42 green:0.10 blue:0.78 alpha:0.95];
        b.tintColor = UIColor.whiteColor;
        b.layer.cornerRadius = 17;
        b.titleLabel.font = [UIFont boldSystemFontOfSize:14];
        [b setTitle:@"تعديل" forState:UIControlStateNormal];
        [b addTarget:[VXActions shared] action:@selector(editProfile:) forControlEvents:UIControlEventTouchUpInside];
        [root addSubview:b];
    }
    CGFloat top = 8;
    if (@available(iOS 11.0, *)) top = root.safeAreaInsets.top + 8;
    b.frame = CGRectMake(root.bounds.size.width - 84, top, 68, 34);
    [root bringSubviewToFront:b];
    VXApplyProfile(root);
}

@implementation VXActions
+ (instancetype)shared {
    static VXActions *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [VXActions new]; });
    return s;
}
- (void)editProfile:(UIButton *)sender {
    UIResponder *r = sender;
    while (r && ![r isKindOfClass:UIViewController.class]) r = r.nextResponder;
    UIViewController *vc = (UIViewController *)r;
    if (!vc) return;
    self.profile = vc.view;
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

static NSString *VXText(NSString *t) {
    if ([t containsString:@"TOJI"])
        return [NSUserDefaults.standardUserDefaults objectForKey:@"velix.name"] ?: @"مستخدم VELIX";
    NSDictionary *tabs = @{@"Home": @"الرئيسية", @"List": @"المكتبة", @"My Page": @"حسابي"};
    return tabs[t] ?: t;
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
        Class page = NSClassFromString(@"KTUniversalViewController");
        SEL didLayout = @selector(viewDidLayoutSubviews);
        VXHook(page, didLayout, ^id(IMP orig) {
            return ^(UIViewController *self) {
                ((void (*)(id, SEL))orig)(self, didLayout);
                VXShowEditButton(self);
            };
        });
        SEL didAppear = @selector(viewDidAppear:);
        VXHook(page, didAppear, ^id(IMP orig) {
            return ^(UIViewController *self, BOOL animated) {
                ((void (*)(id, SEL, BOOL))orig)(self, didAppear, animated);
                VXShowEditButton(self);
                /* محتوى الصفحة يُبنى بعد ظهورها بقليل */
                for (NSNumber *delay in @[@0.3, @1.0, @2.0]) {
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                                   dispatch_get_main_queue(), ^{ VXShowEditButton(self); });
                }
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
                if ([t isKindOfClass:NSString.class]) t = VXText(t);
                if ([t isKindOfClass:NSString.class])
                    t = [t stringByReplacingOccurrencesOfString:@"HiTV" withString:@"VELIX"
                            options:NSCaseInsensitiveSearch range:NSMakeRange(0, t.length)];
                ((void (*)(id, SEL, NSString *))orig)(self, setText, t);
            };
        });

        SEL setTitle = @selector(setTitle:forState:);
        VXHook(UIButton.class, setTitle, ^id(IMP orig) {
            return ^(UIButton *self, NSString *t, UIControlState state) {
                if ([t isKindOfClass:NSString.class]) t = VXText(t);
                ((void (*)(id, SEL, NSString *, UIControlState))orig)(self, setTitle, t, state);
            };
        });

        SEL setImage = @selector(setImage:);
        VXHook(UIImageView.class, setImage, ^id(IMP orig) {
            return ^(UIImageView *self, UIImage *img) {
                if (objc_getAssociatedObject(self, &kVXAvatar)) {
                    NSData *data = [NSUserDefaults.standardUserDefaults objectForKey:@"velix.avatar"];
                    if (data) img = [UIImage imageWithData:data];
                }
                ((void (*)(id, SEL, UIImage *))orig)(self, setImage, img);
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
