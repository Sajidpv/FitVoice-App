# Banners

Everything is drawn from the real app: its own screens, figures, colours and fonts.

| Where | Folder | Note |
|---|---|---|
| Play Store icon | `play-store/icon-512.png` | |
| Play Store feature graphic | `play-store/feature-graphic-1024x500.png` | No phone in it and no "download now": Google allows neither |
| Play Store phone screenshots | `play-store/phone-1080x1920/` | 8, the most Google takes. Upload in order |
| Play Store video | `videos/youtube-promo-1920x1080.mp4` | Put it on YouTube, public or unlisted, ads off, then give Google the link |
| App Store screenshots | `app-store/iphone-6.9-1320x2868/` | Draft: Apple wants screens of the iOS app, which has not been built yet |
| App Store preview | `videos/app-store-preview-886x1920.mp4` | Draft, for the same reason |
| Instagram carousel | `social/instagram-carousel-1080x1350/` | 7 slides, post them together in order |
| Instagram posts | `social/instagram-post-1080x1350/`, `social/instagram-post-malayalam-1080x1350/` | |
| Stories | `social/story-1080x1920/` | Words stay clear of Instagram's buttons |
| Reels, Shorts, Status | `videos/reel-story-1080x1920.mp4` | |
| Feed video | `videos/feed-1080x1350.mp4` | |
| Links, X, LinkedIn, Facebook, YouTube | `social/*.png` | |

Texts to go with them: `CAPTIONS.md`.

## Before publishing

- Google's rule: no "best", "free", "new", "#1", prices or "install now" in store images.
- Instagram and Facebook ads: do not name an illness or say anything about the viewer's body, and show no before and after.
- The numbers in the screens are examples, not a real person's results.
- The music was made for these films by `tool/sound.py`; nobody else owns it.

## Changing them

    cp banners/tool/capture_test.dart test/app/zz_capture_test.dart
    BANNER_OUT=/tmp/cap flutter test --update-goldens test/app/zz_capture_test.dart; rm test/app/zz_capture_test.dart
    node banners/tool/make.js /tmp/cap banners            # all images, or add part of a name
    node banners/tool/film.js /tmp/cap /tmp/films reel    # frames for one film: reel, feed, promo or preview
