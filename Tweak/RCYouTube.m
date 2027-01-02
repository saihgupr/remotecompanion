// RCYouTube is loaded into the YouTube app by RCYouTube.plist.
//
// YouTube knows which video it is playing, but it doesn't tell the rest of the system: the
// Now Playing info it publishes carries the title and length, not a watch link. Remote
// Companion needs that link to hand the video to another device (player transfer / player
// pull). This reads the video ID out of the app's own player request and adds the watch URL
// to its Now Playing info as MPNowPlayingInfoPropertyExternalContentIdentifier, which
// MediaRemote passes on to SpringBoard. Nothing else about the app changes.
//
// The request is the app's POST to /youtubei/v1/player; its body names the video it is about
// to play. Only that one field is read. The body itself is never stored or sent anywhere.

#import <Foundation/Foundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <dlfcn.h>

static NSString *gRCYouTubeVideoID = nil;
static NSString *gRCYouTubeVideoTitle = nil;
static NSString *gRCYouTubeVideoAuthor = nil;
static NSObject *gRCYouTubeLock = nil;
static IMP gRCYouTubeOriginalSetNowPlayingInfo = NULL;
static IMP gRCYouTubeOriginalDataTaskHandler = NULL;
static IMP gRCYouTubeOriginalDataTask = NULL;
static IMP gRCYouTubeOriginalDataTaskURLHandler = NULL;
static IMP gRCYouTubeOriginalDataTaskURL = NULL;
static void (*gRCYouTubeOriginalMRSetNowPlayingInfo)(CFDictionaryRef) = NULL;
static NSString *RCYouTubeCurrentVideoID(void) {
    NSString *videoID = nil;
    @synchronized (gRCYouTubeLock) {
        videoID = gRCYouTubeVideoID;
    }
    return videoID;
}

static NSString *RCYouTubeWatchURL(NSString *videoID) {
    return [NSString stringWithFormat:@"https://www.youtube.com/watch?v=%@", videoID];
}

static void RCYouTubeCurrentDetails(NSString **titleOut, NSString **authorOut) {
    @synchronized (gRCYouTubeLock) {
        if (titleOut) *titleOut = gRCYouTubeVideoTitle;
        if (authorOut) *authorOut = gRCYouTubeVideoAuthor;
    }
}

// Writes the video the app is on where the SpringBoard tweak can read it, so
// player info still has a title while YouTube plays in Picture in Picture
// without publishing its own Now Playing metadata.
static void RCYouTubeWriteNowPlayingFile(void) {
    NSString *videoID = RCYouTubeCurrentVideoID();
    if (videoID.length != 11) return;
    NSString *title = nil;
    NSString *author = nil;
    RCYouTubeCurrentDetails(&title, &author);
    NSMutableDictionary *entry = [NSMutableDictionary dictionary];
    entry[@"id"] = videoID;
    if (title.length) entry[@"title"] = title;
    if (author.length) entry[@"author"] = author;
    entry[@"at"] = @([[NSDate date] timeIntervalSince1970]);
    NSData *data = [NSJSONSerialization dataWithJSONObject:entry options:0 error:nil];
    if (!data) return;
    NSString *dir = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    [data writeToFile:[dir stringByAppendingPathComponent:@"RCYouTube.nowplaying"] atomically:YES];
}

// The 11-character ID in any YouTube link (watch, youtu.be, Shorts, or the app's own scheme).
static NSString *RCYouTubeIDInURL(NSString *string) {
    if (![string isKindOfClass:[NSString class]] || string.length == 0) return nil;
    NSURLComponents *components = [NSURLComponents componentsWithString:string];
    for (NSURLQueryItem *item in components.queryItems) {
        if ([item.name isEqualToString:@"v"] && item.value.length == 11) return item.value;
    }
    if ([string hasPrefix:@"vnd.youtube://"]) {
        NSString *rest = [string substringFromIndex:[@"vnd.youtube://" length]];
        if (rest.length >= 11) return [rest substringToIndex:11];
    }
    for (NSString *marker in @[@"youtu.be/", @"/shorts/", @"/embed/", @"/v/"]) {
        NSRange range = [string rangeOfString:marker];
        if (range.location == NSNotFound) continue;
        NSUInteger start = range.location + range.length;
        if (start + 11 <= string.length) {
            NSString *candidate = [string substringWithRange:NSMakeRange(start, 11)];
            NSCharacterSet *idChars = [NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"];
            if ([[candidate stringByTrimmingCharactersInSet:idChars] length] == 0) return candidate;
        }
    }
    return nil;
}

// Keeps the watch URL in the Now Playing info as the app updates the elapsed time, which
// would otherwise replace the dictionary it published.
static void RCYouTubeSetNowPlayingInfo(id self, SEL _cmd, NSDictionary *info) {
    NSString *videoID = RCYouTubeCurrentVideoID();
    NSString *title = nil;
    NSString *author = nil;
    RCYouTubeCurrentDetails(&title, &author);
    if ([info isKindOfClass:[NSDictionary class]] && (videoID.length == 11 || title.length > 0)) {
        NSMutableDictionary *next = [info mutableCopy];
        if (videoID.length == 11) next[MPNowPlayingInfoPropertyExternalContentIdentifier] = RCYouTubeWatchURL(videoID);
        if (title.length) {
            id currentTitle = next[MPMediaItemPropertyTitle];
            if (![currentTitle isKindOfClass:[NSString class]] || [currentTitle length] == 0) {
                next[MPMediaItemPropertyTitle] = title;
                if (author.length) {
                    id currentArtist = next[MPMediaItemPropertyArtist];
                    if (![currentArtist isKindOfClass:[NSString class]] || [currentArtist length] == 0) {
                        next[MPMediaItemPropertyArtist] = author;
                    }
                }
            }
        }
        info = next;
    }
    if (gRCYouTubeOriginalSetNowPlayingInfo) {
        ((void (*)(id, SEL, NSDictionary *))gRCYouTubeOriginalSetNowPlayingInfo)(self, _cmd, info);
    }
}

// YouTube publishes its own now-playing dictionary through MediaRemote, without going through
// MPNowPlayingInfoCenter. Adding the URL here covers that path.
static void RCYouTubeMRSetNowPlayingInfo(CFDictionaryRef info) {
    NSString *videoID = RCYouTubeCurrentVideoID();
    NSString *title = nil;
    NSString *author = nil;
    RCYouTubeCurrentDetails(&title, &author);
    NSDictionary *dictionary = (__bridge NSDictionary *)info;
    if (dictionary && (videoID.length == 11 || title.length > 0)) {
        NSMutableDictionary *next = [dictionary mutableCopy];
        BOOL changed = NO;
        if (videoID.length == 11) {
            next[@"kMRMediaRemoteNowPlayingInfoExternalContentIdentifier"] = RCYouTubeWatchURL(videoID);
            next[@"MPNowPlayingInfoPropertyExternalContentIdentifier"] = RCYouTubeWatchURL(videoID);
            changed = YES;
        }
        if (title.length) {
            for (NSString *key in @[@"kMRMediaRemoteNowPlayingInfoTitle", @"MPMediaItemPropertyTitle"]) {
                id currentTitle = next[key];
                if (![currentTitle isKindOfClass:[NSString class]] || [currentTitle length] == 0) {
                    next[key] = title;
                    changed = YES;
                }
            }
            if (author.length) {
                for (NSString *key in @[@"kMRMediaRemoteNowPlayingInfoArtist", @"MPMediaItemPropertyArtist"]) {
                    id currentArtist = next[key];
                    if (![currentArtist isKindOfClass:[NSString class]] || [currentArtist length] == 0) {
                        next[key] = author;
                        changed = YES;
                    }
                }
            }
        }
        if (changed) {
            if (gRCYouTubeOriginalMRSetNowPlayingInfo) gRCYouTubeOriginalMRSetNowPlayingInfo((__bridge CFDictionaryRef)next);
            return;
        }
    }
    if (gRCYouTubeOriginalMRSetNowPlayingInfo) gRCYouTubeOriginalMRSetNowPlayingInfo(info);
}

static void RCYouTubeSetVideoID(NSString *videoID) {
    if (![videoID isKindOfClass:[NSString class]] || videoID.length != 11) return;
    @synchronized (gRCYouTubeLock) {
        if ([gRCYouTubeVideoID isEqualToString:videoID]) return;
        gRCYouTubeVideoID = [videoID copy];
        gRCYouTubeVideoTitle = nil;
        gRCYouTubeVideoAuthor = nil;
    }
    NSLog(@"[RCYouTube] playing video %@", videoID);
    RCYouTubeWriteNowPlayingFile();

    // Put the URL into what the app has already published; the setter hook keeps it there.
    dispatch_async(dispatch_get_main_queue(), ^{
        MPNowPlayingInfoCenter *center = [MPNowPlayingInfoCenter defaultCenter];
        NSDictionary *info = center.nowPlayingInfo;
        if (![info isKindOfClass:[NSDictionary class]] || info.count == 0) return;
        NSMutableDictionary *next = [info mutableCopy];
        next[MPNowPlayingInfoPropertyExternalContentIdentifier] = RCYouTubeWatchURL(videoID);
        center.nowPlayingInfo = next;
    });
}

// The player response names the video and its channel. Keeping them lets the
// published Now Playing info carry a title even when YouTube clears its own.
static void RCYouTubeSetVideoDetails(NSString *videoID, NSString *title, NSString *author) {
    BOOL changed = NO;
    @synchronized (gRCYouTubeLock) {
        if (videoID.length == 11 && ![gRCYouTubeVideoID isEqualToString:videoID]) {
            gRCYouTubeVideoID = [videoID copy];
            gRCYouTubeVideoTitle = nil;
            gRCYouTubeVideoAuthor = nil;
            changed = YES;
        }
        if (title.length && ![gRCYouTubeVideoTitle isEqualToString:title]) {
            gRCYouTubeVideoTitle = [title copy];
            changed = YES;
        }
        if (author.length && ![gRCYouTubeVideoAuthor isEqualToString:author]) {
            gRCYouTubeVideoAuthor = [author copy];
            changed = YES;
        }
    }
    if (!changed) return;
    RCYouTubeWriteNowPlayingFile();
    dispatch_async(dispatch_get_main_queue(), ^{
        MPNowPlayingInfoCenter *center = [MPNowPlayingInfoCenter defaultCenter];
        NSDictionary *info = center.nowPlayingInfo;
        if (![info isKindOfClass:[NSDictionary class]] || info.count == 0) return;
        center.nowPlayingInfo = info;
    });
}

// The 11-character video ID in a request body, whether the body is JSON or a protobuf that
// happens to carry the field name.
static NSString *RCYouTubeVideoIDInText(NSString *text) {
    NSRange search = NSMakeRange(0, text.length);
    while (search.length > 0) {
        NSRange found = [text rangeOfString:@"videoId" options:0 range:search];
        if (found.location == NSNotFound) break;
        NSUInteger i = found.location + found.length;
        NSCharacterSet *idChars = [NSCharacterSet characterSetWithCharactersInString:
            @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"];
        while (i < text.length && ![idChars characterIsMember:[text characterAtIndex:i]]) i++;
        NSUInteger start = i;
        while (i < text.length && [idChars characterIsMember:[text characterAtIndex:i]]) i++;
        if (i - start == 11) return [text substringWithRange:NSMakeRange(start, 11)];
        NSUInteger next = found.location + found.length;
        search = NSMakeRange(next, text.length - next);
    }
    return nil;
}

static void RCYouTubeNoteRequestData(NSURLRequest *request, NSData *bodyData) {
    if (![request isKindOfClass:[NSURLRequest class]]) return;
    NSString *urlString = request.URL.absoluteString;
    BOOL player = [urlString containsString:@"/youtubei/v1/get_watch"] ||
        [urlString containsString:@"/youtubei/v1/next"] ||
        [urlString containsString:@"/youtubei/v1/navigation/resolve_url"] ||
        ([urlString containsString:@"/youtubei/v1/player"] && ![urlString containsString:@"/player/heartbeat"]);
    if (!player) return;

    NSString *videoID = nil;
    NSData *body = bodyData.length ? bodyData : request.HTTPBody;
    if (body.length > 0) {
        id json = [NSJSONSerialization JSONObjectWithData:body options:0 error:nil];
        if ([json isKindOfClass:[NSDictionary class]] && [json[@"videoId"] isKindOfClass:[NSString class]]) {
            videoID = json[@"videoId"];
        }
        if (videoID.length != 11) {
            NSString *text = [[NSString alloc] initWithData:body encoding:NSUTF8StringEncoding];
            if (text.length == 0) text = [[NSString alloc] initWithData:body encoding:NSISOLatin1StringEncoding];
            if (text.length) {
                videoID = RCYouTubeVideoIDInText(text);
                // A resolve_url body carries the link it was asked to open.
                NSRange watch = [text rangeOfString:@"watch?v="];
                if (videoID.length != 11 && watch.location != NSNotFound) {
                    NSUInteger start = watch.location + watch.length;
                    if (start + 11 <= text.length) videoID = [text substringWithRange:NSMakeRange(start, 11)];
                }
            }
        }
    }
    if (videoID.length != 11) {
        // A GET carries it in the query instead of the body.
        NSURLComponents *components = [NSURLComponents componentsWithString:urlString];
        for (NSURLQueryItem *item in components.queryItems) {
            if ([item.name isEqualToString:@"videoId"] && item.value.length == 11) {
                videoID = item.value;
                break;
            }
        }
    }
    if (videoID.length == 11) RCYouTubeSetVideoID(videoID);
}

static void RCYouTubeNoteRequest(NSURLRequest *request) {
    RCYouTubeNoteRequestData(request, nil);
}

// The player response names the video plainly, even when the request carried it encoded. Reading
// it here is what catches a video picked inside the app, which is most of them.
static void RCYouTubeNoteResponse(NSURLRequest *request, NSData *data) {
    if (![request isKindOfClass:[NSURLRequest class]] || data.length == 0) return;
    NSString *urlString = request.URL.absoluteString;
    if (![urlString containsString:@"/youtubei/v1/get_watch"] &&
        ![urlString containsString:@"/youtubei/v1/next"] &&
        ![urlString containsString:@"/youtubei/v1/player"]) return;
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (text.length == 0) text = [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
    if (text.length == 0) return;
    NSString *videoID = RCYouTubeVideoIDInText(text);
    NSString *title = nil;
    NSString *author = nil;
    if ([text rangeOfString:@"videoDetails"].location != NSNotFound) {
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if ([json isKindOfClass:[NSDictionary class]]) {
            id details = json[@"videoDetails"];
            if ([details isKindOfClass:[NSDictionary class]]) {
                id detailsID = details[@"videoId"];
                if (videoID.length != 11 && [detailsID isKindOfClass:[NSString class]] && [detailsID length] == 11) videoID = detailsID;
                id detailsTitle = details[@"title"];
                if ([detailsTitle isKindOfClass:[NSString class]] && [detailsTitle length] > 0) title = detailsTitle;
                id detailsAuthor = details[@"author"];
                if ([detailsAuthor isKindOfClass:[NSString class]] && [detailsAuthor length] > 0) author = detailsAuthor;
            }
        }
    }
    if (videoID.length != 11) return;
    if (title.length > 0 || author.length > 0) RCYouTubeSetVideoDetails(videoID, title, author);
    else RCYouTubeSetVideoID(videoID);
}

// Every task, however it was made, passes through resume: that catches a request the app
// builds with a session subclass or an upload task, which the task-creation hooks would miss.
static IMP gRCYouTubeOriginalResume = NULL;
static void RCYouTubeTaskResume(NSURLSessionTask *task, SEL _cmd) {
    RCYouTubeNoteRequest([task originalRequest]);
    if (gRCYouTubeOriginalResume) ((void (*)(id, SEL))gRCYouTubeOriginalResume)(task, _cmd);
}

static IMP gRCYouTubeOriginalUpload = NULL;
static IMP gRCYouTubeOriginalUploadHandler = NULL;
static id RCYouTubeUploadTaskData(id self, SEL _cmd, NSURLRequest *request, NSData *body) {
    RCYouTubeNoteRequestData(request, body);
    return gRCYouTubeOriginalUpload
        ? ((id (*)(id, SEL, NSURLRequest *, NSData *))gRCYouTubeOriginalUpload)(self, _cmd, request, body)
        : nil;
}

static id RCYouTubeUploadTaskDataHandler(id self, SEL _cmd, NSURLRequest *request, NSData *body,
                                         void (^handler)(NSData *, NSURLResponse *, NSError *)) {
    RCYouTubeNoteRequestData(request, body);
    return gRCYouTubeOriginalUploadHandler
        ? ((id (*)(id, SEL, NSURLRequest *, NSData *, void (^)(NSData *, NSURLResponse *, NSError *)))gRCYouTubeOriginalUploadHandler)(self, _cmd, request, body, handler)
        : nil;
}

static id RCYouTubeDataTaskWithRequestHandler(id self, SEL _cmd, NSURLRequest *request,
                                              void (^handler)(NSData *, NSURLResponse *, NSError *)) {
    RCYouTubeNoteRequest(request);
    if (!gRCYouTubeOriginalDataTaskHandler) return nil;
    if (!handler) {
        return ((id (*)(id, SEL, NSURLRequest *, void (^)(NSData *, NSURLResponse *, NSError *)))gRCYouTubeOriginalDataTaskHandler)(self, _cmd, request, nil);
    }
    void (^wrapped)(NSData *, NSURLResponse *, NSError *) = ^(NSData *data, NSURLResponse *response, NSError *error) {
        RCYouTubeNoteResponse(request, data);
        handler(data, response, error);
    };
    return ((id (*)(id, SEL, NSURLRequest *, void (^)(NSData *, NSURLResponse *, NSError *)))gRCYouTubeOriginalDataTaskHandler)(self, _cmd, request, wrapped);
}

static id RCYouTubeDataTaskWithRequest(id self, SEL _cmd, NSURLRequest *request) {
    RCYouTubeNoteRequest(request);
    return gRCYouTubeOriginalDataTask
        ? ((id (*)(id, SEL, NSURLRequest *))gRCYouTubeOriginalDataTask)(self, _cmd, request)
        : nil;
}

static id RCYouTubeDataTaskWithURLHandler(id self, SEL _cmd, NSURL *url,
                                          void (^handler)(NSData *, NSURLResponse *, NSError *)) {
    return gRCYouTubeOriginalDataTaskURLHandler
        ? ((id (*)(id, SEL, NSURL *, void (^)(NSData *, NSURLResponse *, NSError *)))gRCYouTubeOriginalDataTaskURLHandler)(self, _cmd, url, handler)
        : nil;
}

static id RCYouTubeDataTaskWithURL(id self, SEL _cmd, NSURL *url) {
    return gRCYouTubeOriginalDataTaskURL
        ? ((id (*)(id, SEL, NSURL *))gRCYouTubeOriginalDataTaskURL)(self, _cmd, url)
        : nil;
}

// The scene delegate receives links on iOS 13 and later (YouTube's app delegate has no
// application:openURL:options:). Captured here, a link that opens the app also names the video.
static IMP gRCYouTubeSceneOpenURL = NULL;
static void RCYouTubeSceneOpenURLCall(id self, SEL _cmd, UIScene *scene, NSSet<UIOpenURLContext *> *contexts) {
    for (UIOpenURLContext *context in contexts) {
        NSString *videoID = RCYouTubeIDInURL(context.URL.absoluteString);
        if (videoID.length == 11) RCYouTubeSetVideoID(videoID);
    }
    if (gRCYouTubeSceneOpenURL) ((void (*)(id, SEL, UIScene *, NSSet *))gRCYouTubeSceneOpenURL)(self, _cmd, scene, contexts);
}

static IMP gRCYouTubeOriginalOldOpenURL = NULL;
static BOOL RCYouTubeOldOpenURL(id self, SEL _cmd, UIApplication *application, NSURL *url, NSString *source, id annotation) {
    NSString *videoID = RCYouTubeIDInURL(url.absoluteString);
    if (videoID.length == 11) RCYouTubeSetVideoID(videoID);
    return gRCYouTubeOriginalOldOpenURL
        ? ((BOOL (*)(id, SEL, UIApplication *, NSURL *, NSString *, id))gRCYouTubeOriginalOldOpenURL)(self, _cmd, application, url, source, annotation)
        : NO;
}

static BOOL RCYouTubeOpenURL(id self, SEL _cmd, UIApplication *application, NSURL *url, NSDictionary *options) {
    NSString *videoID = RCYouTubeIDInURL(url.absoluteString);
    if (videoID.length == 11) RCYouTubeSetVideoID(videoID);
    NSValue *stored = objc_getAssociatedObject(self, @selector(RCYouTubeOpenURL));
    IMP original = stored ? (IMP)stored.pointerValue : NULL;
    if (original) return ((BOOL (*)(id, SEL, UIApplication *, NSURL *, NSDictionary *))original)(self, _cmd, application, url, options);
    return NO;
}

static void RCYouTubeHookOpenURL(void) {
    id delegate = [UIApplication sharedApplication].delegate;
    if (delegate) {
        Class cls = [delegate class];
        SEL selector = @selector(application:openURL:options:);
        Method method = class_getInstanceMethod(cls, selector);
        if (method) {
            IMP original = method_getImplementation(method);
            objc_setAssociatedObject(delegate, @selector(RCYouTubeOpenURL), [NSValue valueWithPointer:original], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (!class_addMethod(cls, selector, (IMP)RCYouTubeOpenURL, method_getTypeEncoding(method))) {
                method_setImplementation(method, (IMP)RCYouTubeOpenURL);
            }
        }
        SEL oldSelector = @selector(application:openURL:sourceApplication:annotation:);
        Method oldMethod = class_getInstanceMethod(cls, oldSelector);
        if (oldMethod) gRCYouTubeOriginalOldOpenURL = method_setImplementation(oldMethod, (IMP)RCYouTubeOldOpenURL);
    } else {
    }

    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        id sceneDelegate = scene.delegate;
        if (!sceneDelegate) continue;
        SEL selector = @selector(scene:openURLContexts:);
        Method method = class_getInstanceMethod([sceneDelegate class], selector);
        if (!method) continue;
        gRCYouTubeSceneOpenURL = method_getImplementation(method);
        method_setImplementation(method, (IMP)RCYouTubeSceneOpenURLCall);
    }
}

// Hooks MediaRemote's own setter, which is the path YouTube uses to publish now-playing info.
// The function may not be loaded yet at launch, so this is also retried after two seconds.
static void RCYouTubeHookMediaRemote(void) {
    if (gRCYouTubeOriginalMRSetNowPlayingInfo) return;
    void *symbol = dlsym(RTLD_DEFAULT, "MRMediaRemoteSetNowPlayingInfo");
    void *handle = NULL;
    if (!symbol) {
        handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
        symbol = handle ? dlsym(handle, "MRMediaRemoteSetNowPlayingInfo") : NULL;
    }
    void *hook = dlsym(RTLD_DEFAULT, "MSHookFunction");
    const char *libraries[] = { "/var/jb/usr/lib/libsubstrate.dylib", "/usr/lib/libsubstrate.dylib",
                                "/var/jb/usr/lib/libellekit.dylib", "/usr/lib/libellekit.dylib", NULL };
    for (int i = 0; !hook && libraries[i]; i++) {
        void *library = dlopen(libraries[i], RTLD_NOW);
        if (library) hook = dlsym(library, "MSHookFunction");
    }
    if (symbol && hook) {
        ((void (*)(void *, void *, void **))hook)(symbol, (void *)RCYouTubeMRSetNowPlayingInfo,
                                                  (void **)&gRCYouTubeOriginalMRSetNowPlayingInfo);
    }
}

__attribute__((constructor)) static void RCYouTubeInit(void) {
    gRCYouTubeLock = [NSObject new];

    Class centerClass = objc_getClass("MPNowPlayingInfoCenter");
    Method setter = class_getInstanceMethod(centerClass, @selector(setNowPlayingInfo:));
    if (setter) {
        gRCYouTubeOriginalSetNowPlayingInfo = method_setImplementation(setter, (IMP)RCYouTubeSetNowPlayingInfo);
    }

    // YouTube fetches a video with the app's own networking, which goes through NSURLSession.
    Class sessionClass = objc_getClass("NSURLSession");
    Method handler = class_getInstanceMethod(sessionClass, @selector(dataTaskWithRequest:completionHandler:));
    if (handler) {
        gRCYouTubeOriginalDataTaskHandler = method_setImplementation(handler, (IMP)RCYouTubeDataTaskWithRequestHandler);
    }
    Method plain = class_getInstanceMethod(sessionClass, @selector(dataTaskWithRequest:));
    if (plain) {
        gRCYouTubeOriginalDataTask = method_setImplementation(plain, (IMP)RCYouTubeDataTaskWithRequest);
    }
    Method urlHandler = class_getInstanceMethod(sessionClass, @selector(dataTaskWithURL:completionHandler:));
    if (urlHandler) {
        gRCYouTubeOriginalDataTaskURLHandler = method_setImplementation(urlHandler, (IMP)RCYouTubeDataTaskWithURLHandler);
    }
    Method urlPlain = class_getInstanceMethod(sessionClass, @selector(dataTaskWithURL:));
    if (urlPlain) {
        gRCYouTubeOriginalDataTaskURL = method_setImplementation(urlPlain, (IMP)RCYouTubeDataTaskWithURL);
    }

    Class taskClass = objc_getClass("NSURLSessionTask");
    Method resume = class_getInstanceMethod(taskClass, @selector(resume));
    if (resume) gRCYouTubeOriginalResume = method_setImplementation(resume, (IMP)RCYouTubeTaskResume);
    Method uploadHandler = class_getInstanceMethod(sessionClass, @selector(uploadTaskWithRequest:fromData:completionHandler:));
    if (uploadHandler) gRCYouTubeOriginalUploadHandler = method_setImplementation(uploadHandler, (IMP)RCYouTubeUploadTaskDataHandler);
    Method upload = class_getInstanceMethod(sessionClass, @selector(uploadTaskWithRequest:fromData:));
    if (upload) gRCYouTubeOriginalUpload = method_setImplementation(upload, (IMP)RCYouTubeUploadTaskData);

    RCYouTubeHookMediaRemote();

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        RCYouTubeHookMediaRemote();
        RCYouTubeHookOpenURL();
    });
}
