# AndroidX WebKit

The offline packaging script uses the unmodified [AndroidX WebKit 1.12.1 AAR from Google Maven](https://dl.google.com/dl/android/maven2/androidx/webkit/webkit/1.12.1/webkit-1.12.1.aar). The normal Gradle build uses the same artifact by Maven coordinate. Its Apache 2.0 license is included in the AAR and the offline APK under `META-INF/androidx/webkit/webkit/LICENSE.txt`.

The SHA-256 checked before offline packaging is `18A0A51AD129E0C8563F031D46C8A7E61169F56AE84E562A0D75686941262111`.

[CookieManagerCompat.getCookieInfo](https://developer.android.com/reference/androidx/webkit/CookieManagerCompat) requires the installed WebView provider to support `GET_COOKIE_INFO`. Older providers can still log in, sync and use the encrypted data cache. They skip native session restoration.
