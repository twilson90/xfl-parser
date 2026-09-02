package xfl.core;

import haxe.io.Bytes;
import haxe.io.Path;
import xfl.core.Types;
import haxe.crypto.Md5;
#if sys
import sys.io.File;
import sys.FileSystem;
#end

using StringTools;

class Media extends Entity {
	public var _type:MediaType = UNKNOWN;
	public var name:String;
	public var href:String;
	public var binDataHref:String;

	private var _data:Bytes;
	private var _mime:String;

	public var mime(get, never):String;
	public var nameWithExt(get, never):String;
	public var path(get, never):String;
	public var binDataPath(get, never):String;
	public var data(get, never):Bytes;

	public function new(type:MediaType, document:Document) {
		_type = type;
		super(document);
	}

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			_type: _type,
			name: name,
			href: href,
		});
	}

	function get_path() {
		return Path.join([document.dir, href]);
	}

	function get_mime() {
		if (_mime == null) {
			if (data == null) {
				_mime = Mime.getMimeFromExtension(Path.extension(href));
			}
		}
		return _mime;
	}

	function get_binDataPath() {
		return Path.join([document.dir, "bin", binDataHref]);
	}

	function _read() {
		if (document._zipEntryMap != null) {
			var entry = document._zipEntryMap.get(href);
			if (entry != null) {
				_data = haxe.zip.Reader.unzip(entry);
				return;
			}
		}
		#if sys
		if (FileSystem.exists(path)) {
			_data = File.getBytes(path);
			return;
		}

		if (FileSystem.exists(binDataPath)) {
			_recover();
		}
		#end

		if (_data == null) {
			_data = Bytes.alloc(0);
		}
	}

	function get_data() {
		if (_data == null)
			_read();
		return _data;
	}

	function get_nameWithExt() {
		var ext = Mime.getExtension(mime);
		if (name.endsWith("." + ext))
			return name;
		else
			return name + "." + ext;
	}

	function _recover() {
		throw "Recover not implemented.";
	}

	public function recover() {
		#if sys
		if (FileSystem.exists(path))
			return;

		// var recoverDir = Path.join([document.dir, "LIBRARY", ".recovered"]);
		var binDataPath = this.binDataPath;
		var binDataExists = FileSystem.exists(binDataPath);
		if (binDataExists) {
			trace('${name}: External file not found, recovering from binData: ' + binDataPath);

			_recover();

			if (_data != null) {
				// var newName = name.split("/").pop() + "_" + Md5.encode(binDataHref) + "." + Mime.getExtension(mime);
				// var href = newName;
				// var recoverFilePath = Path.join([recoverDir, href]);
				var dir = Path.directory(path);
				if (!FileSystem.exists(dir))
					FileSystem.createDirectory(dir);
				File.saveBytes(path, _data);
				// var relPath = Utils.relativePath(document.dir, recoverFilePath);
				// if (relPath.substr(0, 3) == "../") {
				// 	href = recoverFilePath;
				// } else {
				// 	href = "./" + relPath;
				// }
			}
		} else {
			trace('${name}: Bin data file "${binDataPath}" not found.');
		}
		#end
	}
}
