package nl.ajd1685.receptenapp

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Een map die de gebruiker één keer kiest (Storage Access Framework), waar de app
 * daarna zelf back-ups in mag zetten en oude back-ups uit mag weghalen.
 *
 * Daarnaast: recepten die vanuit andere apps worden gedeeld (link, tekst, foto, PDF)
 * en PDF-pagina's omzetten naar plaatjes voor de tekstherkenning.
 */
class MainActivity : FlutterActivity() {
    private var wachtend: MethodChannel.Result? = null
    private val hoofd = Handler(Looper.getMainLooper())
    private var importKanaal: MethodChannel? = null
    private var gedeeld: Map<String, String?>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) leesGedeeld(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (leesGedeeld(intent)) importKanaal?.invokeMethod("gedeeld", null)
    }

    /** Bewaart wat er gedeeld is, tot de app het ophaalt. */
    private fun leesGedeeld(intent: Intent?): Boolean {
        if (intent?.action != Intent.ACTION_SEND) return false
        val type = intent.type ?: ""
        if (type.startsWith("text/")) {
            val tekst = listOfNotNull(
                intent.getStringExtra(Intent.EXTRA_SUBJECT),
                intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
            ).joinToString("\n")
            gedeeld = mapOf("soort" to "tekst", "tekst" to tekst)
            return true
        }
        @Suppress("DEPRECATION")
        val bron = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM) ?: return false
        return try {
            val soort = if (type == "application/pdf") "pdf" else "foto"
            val doel = File(cacheDir, "gedeeld-" + System.currentTimeMillis() + if (soort == "pdf") ".pdf" else ".jpg")
            contentResolver.openInputStream(bron)!!.use { invoer -> doel.outputStream().use { invoer.copyTo(it) } }
            gedeeld = mapOf("soort" to soort, "pad" to doel.absolutePath)
            true
        } catch (e: Exception) {
            false
        }
    }

    /** Zet de eerste pagina's van een PDF om in PNG-bestanden (voor de tekstherkenning). */
    private fun pdfPaginas(pad: String, max: Int): List<String> {
        val uit = mutableListOf<String>()
        ParcelFileDescriptor.open(File(pad), ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
            PdfRenderer(fd).use { pdf ->
                for (i in 0 until minOf(pdf.pageCount, max)) {
                    pdf.openPage(i).use { pagina ->
                        // Ongeveer 200 dpi: scherp genoeg voor tekstherkenning.
                        val schaal = 200f / 72f
                        val bitmap = Bitmap.createBitmap(
                            (pagina.width * schaal).toInt(), (pagina.height * schaal).toInt(), Bitmap.Config.ARGB_8888
                        )
                        bitmap.eraseColor(Color.WHITE)
                        pagina.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                        val doel = File(cacheDir, "pdfpagina-" + System.currentTimeMillis() + "-" + i + ".png")
                        doel.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
                        bitmap.recycle()
                        uit.add(doel.absolutePath)
                    }
                }
            }
        }
        return uit
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        importKanaal = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "recepten/import").also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "haalGedeeld" -> {
                        result.success(gedeeld)
                        gedeeld = null
                    }
                    "pdfPaginas" -> opAchtergrond(result) {
                        pdfPaginas(call.argument<String>("pad")!!, call.argument<Int>("max") ?: 3)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "recepten/backupmap")
            .setMethodCallHandler { call, result ->
                val map = call.argument<String>("map")?.let(Uri::parse)
                when (call.method) {
                    "kies" -> {
                        wachtend?.success(null)
                        wachtend = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                        )
                        try {
                            startActivityForResult(intent, KIES)
                        } catch (e: Exception) {
                            wachtend = null
                            result.error("fout", e.message, null)
                        }
                    }
                    "toegang" -> result.success(
                        contentResolver.persistedUriPermissions.any { it.uri == map && it.isWritePermission }
                    )
                    "naam" -> opAchtergrond(result) { naamVan(map!!) }
                    "bestanden" -> opAchtergrond(result) { kinderen(map!!).map { it.second } }
                    "schrijf" -> opAchtergrond(result) {
                        val naam = call.argument<String>("naam")!!
                        val bytes = call.argument<ByteArray>("bytes")!!
                        // Bestaat het al (zelfde dag), dan eerst weg: anders maakt Android "naam (1).json".
                        kinderen(map!!).filter { it.second == naam }.forEach { verwijderDoc(map, it.first) }
                        val ouder = DocumentsContract.buildDocumentUriUsingTree(map, DocumentsContract.getTreeDocumentId(map))
                        val doc = DocumentsContract.createDocument(contentResolver, ouder, "application/json", naam)
                            ?: throw IllegalStateException("Kan geen bestand maken")
                        contentResolver.openOutputStream(doc, "wt")!!.use { it.write(bytes) }
                        true
                    }
                    "verwijder" -> opAchtergrond(result) {
                        val naam = call.argument<String>("naam")!!
                        kinderen(map!!).filter { it.second == naam }.forEach { verwijderDoc(map, it.first) }
                        true
                    }
                    "loslaten" -> {
                        try {
                            contentResolver.releasePersistableUriPermission(
                                map!!, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                            )
                        } catch (_: Exception) {}
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != KIES) return
        val result = wachtend ?: return
        wachtend = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) return result.success(null)
        try {
            contentResolver.takePersistableUriPermission(
                uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
            )
            result.success(uri.toString())
        } catch (e: Exception) {
            result.error("fout", e.message, null)
        }
    }

    private fun opAchtergrond(result: MethodChannel.Result, werk: () -> Any?) {
        Thread {
            try {
                val uit = werk()
                hoofd.post { result.success(uit) }
            } catch (e: Exception) {
                hoofd.post { result.error("fout", e.message, null) }
            }
        }.start()
    }

    private fun naamVan(map: Uri): String? {
        val doc = DocumentsContract.buildDocumentUriUsingTree(map, DocumentsContract.getTreeDocumentId(map))
        contentResolver.query(doc, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) return it.getString(0)
        }
        return null
    }

    /** (document-id, naam) van alles in de map. */
    private fun kinderen(map: Uri): List<Pair<String, String>> {
        val uri = DocumentsContract.buildChildDocumentsUriUsingTree(map, DocumentsContract.getTreeDocumentId(map))
        val lijst = mutableListOf<Pair<String, String>>()
        contentResolver.query(
            uri,
            arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_DISPLAY_NAME),
            null, null, null
        )?.use { while (it.moveToNext()) lijst.add(it.getString(0) to (it.getString(1) ?: "")) }
        return lijst
    }

    private fun verwijderDoc(map: Uri, id: String) {
        DocumentsContract.deleteDocument(contentResolver, DocumentsContract.buildDocumentUriUsingTree(map, id))
    }

    companion object {
        private const val KIES = 4711
    }
}
