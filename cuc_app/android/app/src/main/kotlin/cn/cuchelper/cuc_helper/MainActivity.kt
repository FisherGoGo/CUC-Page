package cn.cuchelper.cuc_helper

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var paths: MethodChannel? = null
    private var campus: CampusChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        campus = CampusChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        paths = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cn.cuchelper/paths")
        paths?.setMethodCallHandler { call, result ->
            when (call.method) {
                "filesDir" -> result.success(filesDir.absolutePath)
                else -> result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        campus?.dispose()
        campus = null
        paths?.setMethodCallHandler(null)
        paths = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
