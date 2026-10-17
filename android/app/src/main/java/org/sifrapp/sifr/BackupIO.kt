package org.sifrapp.sifr

import java.io.ByteArrayInputStream
import java.io.OutputStream
import java.io.File
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream

object BackupIO {
    fun export(store:LibraryStore,output:OutputStream) = export(store.exportJson(),store.articles.mapNotNull{it.localDocumentName}.distinct().map{File(store.assets,it)},output)
    fun export(json:String,pdfs:List<File>,output:OutputStream) {
        ZipOutputStream(output).use { zip ->
            zip.putNextEntry(ZipEntry("library.json"));zip.write(json.toByteArray(Charsets.UTF_8));zip.closeEntry()
            pdfs.forEach { file ->
                val name=file.name
                if(file.isFile){zip.putNextEntry(ZipEntry("Assets/$name"));file.inputStream().use{it.copyTo(zip)};zip.closeEntry()}
            }
        }
    }
    fun import(store:LibraryStore,bytes:ByteArray):Int {
        val (articles,invalid)=unpack(bytes,store.assets);store.lastImportInvalid=invalid
        return store.importArticles(articles)
    }
    fun unpack(bytes:ByteArray,assets:File):Pair<List<Article>,Int> {
        var library:String?=null;val pdfs=mutableMapOf<String,ByteArray>();var total=0
        ZipInputStream(ByteArrayInputStream(bytes)).use { zip ->
            var entries=0
            while(true){val entry=zip.nextEntry?:break;require(++entries<=10000){"Too many backup files."}
                if(entry.isDirectory)continue
                require(!entry.name.contains("..")&&!entry.name.startsWith('/')){"Invalid backup path."}
                val data=ArticleDownloader.readLimited(zip,50_000_000);total+=data.size;require(total<=100_000_000){"Backup is too large."}
                if(entry.name=="library.json"||entry.name.matches(Regex("[^/]+/library\\.json"))){require(library==null){"Multiple libraries in backup."};library=data.toString(Charsets.UTF_8)}
                else if(entry.name.matches(Regex("(?:[^/]+/)?Assets/[A-Za-z0-9._-]+\\.pdf"))){require(data.take(4).toByteArray().toString(Charsets.US_ASCII)=="%PDF"){"Invalid PDF in backup."};pdfs[entry.name.substringAfterLast('/')]=data}
                zip.closeEntry()
            }
        }
        val raw=library?:error("No library.json found in backup.")
        val array=org.json.JSONArray(raw);val articles=LibraryStore.decode(array,skipInvalid=true) // Validate before copying assets.
        pdfs.forEach{(name,data)->val file=File(assets,name);if(!file.exists())file.writeBytes(data)}
        return articles to array.length()-articles.size
    }
}
