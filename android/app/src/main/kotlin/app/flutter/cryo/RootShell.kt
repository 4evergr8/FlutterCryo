package app.flutter.cryo

import android.util.Log
import java.io.DataOutputStream

/// Runs shell commands inside a single `su` session, so a batch of package
/// operations costs one root process spawn instead of one per command.
object RootShell {
    private const val TAG = "CryoRoot"

    fun run(commands: List<String>): Boolean {
        if (commands.isEmpty()) return true
        return try {
            val process = Runtime.getRuntime().exec("su")
            val os = DataOutputStream(process.outputStream)
            for (cmd in commands) {
                os.writeBytes("$cmd\n")
            }
            os.writeBytes("exit\n")
            os.flush()
            val code = process.waitFor()
            val out = process.inputStream.bufferedReader().readText().trim()
            val err = process.errorStream.bufferedReader().readText().trim()
            Log.i(TAG, "exit=$code out=[$out] err=[$err] cmds=$commands")
            code == 0
        } catch (e: Exception) {
            Log.w(TAG, "su session failed: ${e.message}")
            false
        }
    }
}
