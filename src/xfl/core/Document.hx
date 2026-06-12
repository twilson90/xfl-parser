package xfl.core;

import xfl.parser.*;
import haxe.io.Path;
import haxe.ds.StringMap;
import xfl.core.Types;
import xfl.serializer.JSONSerializer;
import haxe.zip.Entry;

@:allow(xfl.core.Media)
class Document extends Entity {
	public var timelines:Collection<Timeline> = new Collection<Timeline>();
	public var media:Collection<Media> = new Collection<Media>();
	public var symbols:Collection<Symbol> = new Collection<Symbol>();
	public var fonts:Collection<Font> = new Collection<Font>();

	public var path:String;
	public var guid:String;
	public var width:Int = 0;
	public var height:Int = 0;
	public var frameRate:Float = 30;

	private var _zipEntryMap:StringMap<Entry>;

	public var dir(get, never):String;
	public var timeline(get, never):Timeline;

	public function getTimeline(name:String):Timeline {
		return timelines.get(name);
	}

	public function getSymbol(name:String):Symbol {
		return symbols.get(name);
	}

	public function getMedia(name:String):Media {
		return media.get(name);
	}

	public function getBitmap(name:String):Bitmap {
		return cast media.get(name);
	}

	public function getSound(name:String):Sound {
		return cast media.get(name);
	}

	public function getFont(name:String):Font {
		return fonts.get(name);
	}

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			guid: guid,
			width: width,
			height: height,
			frameRate: frameRate,
			timelines: timelines,
			symbols: symbols,
			fonts: fonts,
			media: media,
		});
	}

	public function exportZip(outputPath):Void {
		var serializer = new JSONSerializer(this);
		serializer.exportZip(outputPath);
	}

	public function export(dir:String):Void {
		var serializer = new JSONSerializer(this);
		serializer.export(dir);
	}

	static public function fromFile(path:String) {
		var ext = Path.extension(path).toLowerCase();
		switch (ext) {
			case "xfl":
				var parser = new XFLParser();
				return parser.parse(path);
			case "zip":
				var parser = new ZipParser();
				return parser.parse(path);
			default:
				var parser = new JSONParser();
				return parser.parse(path);
		}
	}

	// static private function fix(entity:Entity, parent:Entity) {
	// 	entity.parent = parent;
	// 	for (field in Reflect.fields(entity)) {
	// 		var value = Reflect.field(entity, field);
	// 		if (field == "_parent" || field == "_document")
	// 			continue;
	// 		switch (Type.typeof(value)) {
	// 			case TClass(c):
	// 				switch (c) {
	// 					case Collection.CollectionData:
	// 						var collection:Collection.CollectionData<Dynamic> = cast value;
	// 						for (child in collection) {
	// 							fix(child, entity);
	// 						}
	// 					case Array:
	// 						var array:Array<Dynamic> = cast value;
	// 						if (Std.isOfType(array[0], Entity)) {
	// 							for (child in array) {
	// 								fix(cast child, entity);
	// 							}
	// 						}
	// 					default:
	// 						if (Std.isOfType(value, Entity)) {
	// 							fix(cast value, entity);
	// 						}
	// 				}
	// 			default:
	// 		}
	// 	}
	// }

	override public function get_document():Document {
		return this;
	}

	function get_timeline():Timeline {
		for (timeline in timelines) {
			return timeline;
		}
		return null;
	}

	function get_dir():String {
		return Path.directory(path);
	}
}
