package xfl;

import haxe.crypto.Crc32;
import haxe.crypto.Md5;
import haxe.ds.StringMap;
import haxe.io.Bytes;
import haxe.io.BytesOutput;
import haxe.io.Path;
import haxe.zip.Entry;
import haxe.zip.Writer;
import xfl.core.*;
#if sys
import sys.FileSystem;
import sys.io.File;
#end

class Serializer {
	var document:Document;

	public function new(document:Document) {
		this.document = document;
	}

	public function generateZip(outputPath:String):Bytes {
		var output = new BytesOutput();
		var writer = new Writer(output);
		var files = new List<Entry>();
		for (media in document.media) {
			if (FileSystem.exists(media.path) || media.data != null) {
				var href = "media/" + media.nameWithExt;
				media.href = href;
				addZipEntry(files, href, media.data);
			}
		}
		var documentJson = serialize();
		addZipEntry(files, "document.json", Bytes.ofString(documentJson));
		writer.write(files);
		return output.getBytes();
	}

	public function exportZip(path:String) {
		var bytes = generateZip(path);
		File.saveBytes(path, bytes);
	}

	public function serialize():String {
		throw "Not implemented.";
	}

	public function export(destDir:String) {
		FileSystem.createDirectory(destDir);

		for (media in document.media) {
			var filePath = Path.join([destDir, "media", media.nameWithExt]);
			var mediaDir = Path.directory(filePath);
			FileSystem.createDirectory(mediaDir);
			File.saveBytes(filePath, media.data);
			media.href = Utils.relativePath(destDir, filePath);
		}
		var documentJson = serialize();
		File.saveContent(Path.join([destDir, "document.json"]), documentJson);
	}

	static function addZipEntry(files:List<Entry>, fileName:String, rawData:Bytes) {
		var ext = Mime.getMimeFromFilePath(fileName).toLowerCase();
		var compress = switch (ext) {
			case "image/png", "image/jpeg", "audio/mpeg": false;
			default: true;
		};
		var entry:Entry = {
			fileName: fileName,
			fileTime: Date.now(),
			fileSize: rawData.length,
			dataSize: rawData.length,
			compressed: false,
			data: rawData,
			crc32: Crc32.make(rawData),
		};
		if (compress) {
			haxe.zip.Tools.compress(entry, 8);
		}
		files.add(entry);
	}
}

typedef SerializerOutput = {
	document:String,
	media:String,
}
