package xfl;

import haxe.ds.StringMap;
import haxe.io.Path;

class Mime {
	private static var _map:StringMap<Array<String>>;
	private static var _reverseMap:StringMap<String>;

	private static function init() {
		if (_map != null)
			return;
		_map = new StringMap<Array<String>>();
		_map.set("image/bmp", ["bmp"]);
		_map.set("image/png", ["png"]);
		_map.set("image/jpeg", ["jpg"]);
		_map.set("image/gif", ["gif"]);
		_map.set("audio/mpeg", ["mp3"]);
		_map.set("audio/wav", ["wav"]);
		_map.set("application/octet-stream", ["dat"]);
		_reverseMap = new StringMap<String>();
		for (mime in _map.keys()) {
			for (ext in _map.get(mime)) {
				_reverseMap.set(ext, mime);
			}
		}
	}

	public static function getMimeFromFilePath(path:String):String {
		return getMimeFromExtension(Path.extension(path));
	}

	public static function getMimeFromExtension(ext:String):String {
		init();
		var mime = _reverseMap.get(ext);
		if (mime == null)
			return "application/octet-stream";
		return mime;
	}

	public static function getExtension(mime:String):String {
		return getExtensions(mime)[0];
	}

	public static function getExtensions(mime:String):Array<String> {
		init();
		var ext = _map.get(mime);
		if (ext == null)
			return ["dat"];
		return ext;
	}
}
