# WebView2 SDK

The Windows runner links Microsoft's static WebView2 loader. The SDK archive is
the original [Microsoft.Web.WebView2 1.0.2903.40 package on NuGet](https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/1.0.2903.40/microsoft.web.webview2.1.0.2903.40.nupkg).
Its SHA-256 is checked at configure time. Keeping the package here makes the
Windows build independent of NuGet access. The package's LICENSE.txt and
NOTICE.txt are included in the application under `data/licenses/webview2`.

The installed Evergreen WebView2 Runtime renders the school's pages. The app
uses its own user directory under `%LOCALAPPDATA%\CUC-Helper\Campus`. It
doesn't attach to a user's Edge profile. No WebView2 Runtime installer or
system-wide configuration changes are part of the app.
