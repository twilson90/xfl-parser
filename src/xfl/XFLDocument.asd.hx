package xfl;

import xfl.factory.*;
import sys.FileSystem;
import sys.io.File;
import haxe.xml.Access;
import haxe.io.Path;
import haxe.ds.StringMap;
import haxe.crypto.Md5;
import haxe.ds.Either;
import haxe.Json;
import Lambda;

using StringTools;

class XFLDocument extends XFLEntity {
	// private var uid:Int = 0;
	private var dom:Xml;

	public var dir:String;
	public var domDocumentPath:String;
	public var publishSettingsPath:String;
	public var excludeHiddenLayers:Bool;

	public var libraryDir:String;
	public var binDir:String;

	public var timelines:XFLCollection<XFLTimeline> = new XFLCollection<XFLTimeline>();
	public var media:XFLCollection<XFLMedia> = new XFLCollection<XFLMedia>();
	public var symbols:XFLCollection<XFLSymbol> = new XFLCollection<XFLSymbol>();
	public var bitmaps:XFLCollection<XFLBitmap> = new XFLCollection<XFLBitmap>();
	public var fonts:XFLCollection<XFLFont> = new XFLCollection<XFLFont>();
	public var sounds:XFLCollection<XFLSound> = new XFLCollection<XFLSound>();

	public var width:Int;
	public var height:Int;
	public var frameRate:Int;

	public var timeline(get, never):XFLTimeline;

	static public function fromJSON(json:String):XFLDocument {
		inline function create<T>(t:Class<T>, data:Dynamic) {
			return Type.createEmptyInstance(t);
		}
		// inline function create<T>(t:Class<T>, data:Dynamic) {
		// 	var o = Type.createEmptyInstance(t);
		// 	for (f in Reflect.fields(data)) {
		// 		var value = Reflect.field(data, f);
		// 		var type = Type.typeof(value);
		// 		switch (type) {
		// 			case TObject(c):
		// 				switch (c) {
		// 					case Array:
		// 						//
		// 					case StringMap:
		// 						//
		// 					case String:
		// 						//
		// 					default:
		// 						Reflect.setField(o, f, value);
		// 				}
		// 			// return o;
		// 			default:
		// 				//
		// 		}
		// 	}
		// }

		var o = Json.parse(json);
		var document = create(XFLDocument);
		for (f in Reflect.field(document, "bitmaps")) {
			document.bitmaps.add(create(XFLBitmap, f));
		}
		for (f in Reflect.field(document, "fonts")) {
			create(XFLFont, f);
		}
	}

	public function new(path:String) {
		dir = Path.directory(path);
		domDocumentPath = Path.join([Path.directory(path), "DOMDocument.xml"]);
		libraryDir = Path.join([Path.directory(path), "LIBRARY"]);
		binDir = Path.join([Path.directory(path), "bin"]);

		publishSettingsPath = Path.join([Path.directory(path), "PublishSettings.xml"]);

		var publishSettingsContent = File.getContent(publishSettingsPath);
		var publishSettingsEl = Xml.parse(publishSettingsContent);
		var el = new Access(publishSettingsEl.firstElement());
		for (profile in el.nodes.flash_profile) {
			if (profile.att.current == "true") {
				var flash = profile.node.PublishFlashProperties;
				excludeHiddenLayers = flash.node.InvisibleLayer.innerData == "0";
				break;
			}
		}

		var content = File.getContent(domDocumentPath);
		dom = Xml.parse(content);
		var el = new Access(dom.firstElement());

		super(null, el);

		width = Std.parseInt(el.att.width);
		height = Std.parseInt(el.att.height);
		frameRate = Std.parseInt(el.att.frameRate);

		if (el.hasNode.media) {
			for (mediaEl in el.node.media.elements) {
				switch (mediaEl.name) {
					case "DOMBitmapItem":
						var bitmap = new XFLBitmap(this, mediaEl);
						bitmaps.add(bitmap);
						media.add(bitmap);
					case "DOMSoundItem":
						var sound = new XFLSound(this, mediaEl);
						sounds.add(sound);
						media.add(sound);
				}
			}
		}

		if (el.hasNode.fonts) {
			for (font in el.node.fonts.elements) {
				switch (font.name) {
					case "DOMFont":
						var font = new XFLFont(this, font);
						fonts.add(font);
					default:
				}
			}
		}

		if (el.hasNode.timelines) {
			for (timeline in el.node.timelines.elements) {
				var timeline = new XFLTimeline(this, timeline);
				timelines.add(timeline);
			}
		}

		if (el.hasNode.symbols) {
			for (symbol in el.node.symbols.elements) {
				var symbol = new XFLSymbol(this, symbol);
				symbols.add(symbol);
			}
		}
	}

	public function exportSVG(exportDir:String, svgSettings:SVGSerializer.SVGSerializerSettings) {
		FileSystem.createDirectory(exportDir);
		var svgSerializer = new SVGSerializer();
		var svg = svgSerializer.serialize(this, svgSettings);
		File.saveContent(Path.join([exportDir, "document.svg"]), svg);
	}

	public function exportJSON(exportDir:String) {
		FileSystem.createDirectory(exportDir);
		var jsonSerializer = new JSONSerializer();
		var json = jsonSerializer.serialize(this);
		File.saveContent(Path.join([exportDir, "document.json"]), json);
	}

	public function recover(saveDocument:Bool) {
		var recoverDir = Path.join([document.libraryDir, "recover"]);
		FileSystem.createDirectory(recoverDir);
		var changed = false;
		for (media in this.media) {
			var externalFileExists = FileSystem.exists(media.externalFilePath);
			if (!externalFileExists) {
				var binDataExists = FileSystem.exists(media.binDataPath);
				if (!binDataExists) {
					trace('${media.name}: External file not found.');
					continue;
				}
				trace('${media.name}: External file not found, recovering from binData: ' + media.binDataPath);

				var ext = switch (media.type) {
					case SOUND: (cast(media, XFLSound).isMP3) ? "mp3" : "wav";
					case BITMAP: (cast(media, XFLBitmap).isJPEG) ? "jpg" : "bmp";
					default: "";
				};
				var newName = media.name.split("/").pop() + "_" + Md5.encode(media.binDataPath) + "." + ext;
				var recoverFilePath = Path.join([recoverDir, newName]);

				if (!FileSystem.exists(recoverFilePath)) {
					FileSystem.createDirectory(Path.directory(recoverFilePath));

					switch (media.type) {
						case SOUND:
							var sound:XFLSound = cast media;
							var binData = File.getBytes(media.binDataPath);
							var audioData = XFLDatDecoder.decodeAudio(binData, sound.sampleRate, sound.bitsPerSample, sound.channelCount, sound.sampleCount,
								sound.dataLength);
							File.saveBytes(recoverFilePath, audioData.data);
						case BITMAP:
							var bitmap:XFLBitmap = cast media;
							var bytes = File.getBytes(bitmap.binDataPath);
							if (bitmap.isJPEG) {
								bytes = bytes.sub(0, bytes.length - 16);
								File.saveBytes(recoverFilePath, bytes);
							} else {
								var binData = XFLDatDecoder.decodeImage(bytes, bitmap.isJPEG);
								var bmpData = BitmapEncoder.encode(binData.data, binData.width, binData.height);
								File.saveBytes(recoverFilePath, bmpData);
							}
						default:
					}
					trace('${media.name} recovered to ${recoverFilePath}');
				}

				media._el.att.sourceExternalFilepath = "./" + Utils.relativePath(document.dir, recoverFilePath);
				changed = true;
			}
		}

		if (saveDocument && changed) {
			File.copy(domDocumentPath, domDocumentPath + "_" + Std.string(Date.now().getTime()) + ".bak");
			File.saveContent(domDocumentPath, dom.toString());
		}
	}

	public function get_timeline():XFLTimeline {
		return timelines[0];
	}

	public function getTimeline(name:String):XFLTimeline {
		return timelines.get(name);
	}

	public function getSymbol(name:String):XFLSymbol {
		return symbols.get(name);
	}

	public function getBitmap(name:String):XFLBitmap {
		return bitmaps.get(name);
	}

	public function getFont(name:String):XFLFont {
		return fonts.get(name);
	}

	public function getSound(name:String):XFLSound {
		return sounds.get(name);
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			width: width,
			height: height,
			frameRate: frameRate,
			timelines: timelines,
			symbols: symbols,
			bitmaps: bitmaps,
			fonts: fonts,
			sounds: sounds,
		});
	}

	// public inline function nextId():Int {
	// 	return uid++;
	// }
	// get/set -----

	override function get_document():XFLDocument {
		return this;
	}
}

class XFLEntity {
	private var _document:XFLDocument;
	private var _parent:XFLEntity;
	private var _el:Access;

	// public var id:Int;
	// public var parentId:Int = -1;
	public var parent(get, never):XFLEntity;
	public var document(get, never):XFLDocument;

	public function new(parent:XFLEntity, el:Access) {
		_parent = parent;
		_el = el;
		// id = document.nextId();
		// if (_parent != null) {
		// 	parentId = _parent.id;
		// }
	}

	inline function get_parent():XFLEntity {
		return _parent;
	}

	function get_document():XFLDocument {
		if (_document == null)
			_document = _parent != null ? _parent.document : null;
		return _document;
	}

	public function toJSON():Dynamic {
		return null;
		// return {
		// 	id: id,
		// 	parentId: parentId,
		// };
	}
}

class XFLMedia extends XFLEntity {
	public var type:XFLMediaType;
	public var name:String;
	public var href:String;
	public var binDataHref:String;
	public var externalFilePath:String;
	public var externalFileSize:Int;
	public var dateModified:Int;
	public var binDataPath:String;

	public function parseXML(el:Access) {
		super.parseXML(el);
		type = switch (el.name) {
			case "DOMSoundItem": SOUND;
			case "DOMBitmapItem": BITMAP;
			default: null;
		};
		name = el.att.name;
		href = el.att.name;
		externalFilePath = Path.join([document.dir, el.att.sourceExternalFilepath]);
		externalFileSize = el.has.externalFileSize ? Std.parseInt(el.att.externalFileSize) : 0;
		dateModified = Std.parseInt(el.att.sourceLastImported);

		if (el.has.soundDataHRef) {
			binDataHref = el.att.soundDataHRef;
		} else if (el.has.bitmapDataHRef) {
			binDataHref = el.att.bitmapDataHRef;
		}
		binDataPath = Path.join([document.binDir, binDataHref]);
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			type: type,
			name: name,
			href: href,
		});
	}
}

class XFLSound extends XFLMedia {
	public var isMP3:Bool;
	public var sampleCount:Int;
	public var sampleRate:Int;
	public var channelCount:Int;
	public var bitsPerSample:Int;
	public var dataLength:Int;

	public function parseXML(el:Access) {
		super.parseXML(el);
		var format = el.att.format;
		var split = format.toLowerCase().split(" ");
		sampleCount = Std.parseInt(el.att.sampleCount);
		sampleRate = Std.parseInt(split[0]) * 1000;
		bitsPerSample = Std.parseInt(split[1]);
		channelCount = split[2] == "stereo" ? 2 : 1;
		dataLength = Std.parseInt(el.att.dataLength);
		isMP3 = el.has.cacheFormat; // appears to only be an attribute for MP3s
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			sampleCount: sampleCount,
			sampleRate: sampleRate,
			channelCount: channelCount,
			bitsPerSample: bitsPerSample,
			dataLength: dataLength,
		});
	}
}

class XFLBitmap extends XFLMedia {
	public var width:Int;
	public var height:Int;
	public var isJPEG:Bool;

	public function parseXML(el:Access) {
		super.parseXML(document, el);
		width = Math.round(Std.parseInt(el.att.frameRight) / 20);
		height = Math.round(Std.parseInt(el.att.frameBottom) / 20);
		isJPEG = el.has.isJPEG && el.att.isJPEG == "true";
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			width: width,
			height: height,
		});
	}
}

class XFLFont extends XFLEntity {
	public var name:String;

	public function parseXML(el:Access) {
		super.parseXML(el);
		name = el.att.name;
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), [name,]);
	}
}

class XFLSymbol extends XFLEntity {
	public var path:String;
	public var timeline:XFLTimeline;
	public var href:String;
	public var name:String;
	public var scale9Grid:XFLRectangle;

	public function parseXML(el:Access) {
		super.parseXML(el);
		href = el.att.href;
		path = Path.join([document.libraryDir, href]);
		var content = File.getContent(path);
		var root = new Access(Xml.parse(content).firstElement());
		name = root.att.name;
		timeline = new XFLTimeline(document, new Access(root.node.timeline.x.firstElement()));
		if (el.has.scaleGridLeft) {
			var left = Std.parseFloat(el.att.scaleGridLeft);
			var top = Std.parseFloat(el.att.scaleGridTop);
			var right = Std.parseFloat(el.att.scaleGridRight);
			var bottom = Std.parseFloat(el.att.scaleGridBottom);
			scale9Grid = new XFLRectangle(left, top, right - left, bottom - top);
		}
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			name: name,
			href: href,
			timeline: timeline,
		});
	}
}

class XFLTimeline extends XFLEntity {
	public var name:String;
	public var layers:Array<XFLLayer> = [];
	public var duration:Int;
	public var frames(get, never):Array<XFLFrame>;

	public function parseXML(el:Access) {
		super.parseXML(el);
		name = el.att.name;
		if (el.hasNode.layers) {
			for (layer in el.node.layers.elements) {
				var xflLayer = new XFLLayer(this, layer);
				layers.push(xflLayer);
				duration = Std.int(Math.max(duration, xflLayer.duration));
			}
		}
	}

	function get_frames():Array<XFLFrame> {
		var result:Array<XFLFrame> = [];
		for (layer in layers) {
			for (frame in layer.frames) {
				result.push(frame);
			}
		}
		return result;
	}

	public function getElements(index:Int):Array<XFLElement> {
		var result:Array<XFLElement> = [];
		for (frame in getFrames(index)) {
			for (element in frame.elements) {
				result.push(element);
			}
		}
		return result;
	}

	public function getFrames(index:Int):Array<XFLFrame> {
		var result:Array<XFLFrame> = [];
		var len = layers.length;
		for (i in 0...len) {
			var frame = layers[len - 1 - i].getFrameAt(index);
			if (frame != null) {
				result.push(frame);
			}
		}
		return result;
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			name: name,
			layers: layers,
		});
	}
}

class XFLLayer extends XFLEntity {
	public var timeline(default, null):XFLTimeline;
	public var index:Int;
	public var name:String;
	public var frames:Array<XFLFrame> = [];
	public var visible:Bool;
	public var duration:Int = 0;
	public var layerType:XFLLayerType = NONE;
	public var parentLayerIndex:Int = -1;
	public var frameMap:Map<Int, XFLFrame> = new Map();
	public var parentLayer(get, never):XFLLayer;

	public function parseXML(el:Access) {
		super.parseXML(el);
		this.timeline = timeline;
		name = el.att.name;
		visible = el.has.visible ? el.att.visible == "true" : true;

		if (el.has.parentLayerIndex) {
			parentLayerIndex = Std.parseInt(el.att.parentLayerIndex);
		}

		if (el.has.layerType) {
			layerType = switch (el.att.layerType) {
				case "folder":
					FOLDER;
				case "mask":
					MASK;
				default:
					NONE;
			};
		}

		if (el.hasNode.frames) {
			for (frame in el.node.frames.elements) {
				var xflFrame = new XFLFrame(this, frame);
				frames.push(xflFrame);
				duration = Std.int(Math.max(duration, xflFrame.index + xflFrame.duration));
				for (i in xflFrame.index...(xflFrame.index + xflFrame.duration)) {
					frameMap.set(i, xflFrame);
				}
			}
		}
		index = timeline.layers.length;
	}

	function get_parentLayer():XFLLayer {
		return parentLayerIndex != -1 ? timeline.layers[parentLayerIndex] : null;
	}

	public function getFrameAt(index:Int):XFLFrame {
		return frameMap.get(index);
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			index: index,
			name: name,
			frames: frames,
			visible: visible,
		});
	}
}

class XFLFrame extends XFLEntity {
	public var layer(default, null):XFLLayer;
	public var name:String;
	public var index:Int;
	public var frameArrayIndex:Int;
	public var duration:Int = 1;
	public var tweenType:String;
	public var actionScript:String;
	public var elements:Array<XFLElement> = [];
	public var next(get, never):XFLFrame;
	public var firstSymbolInstance(get, never):XFLSymbolInstance;

	public function parseXML(el:Access) {
		super.parseXML(el);
		this.layer = layer;

		frameArrayIndex = layer.frames.length;
		if (el.has.index) {
			index = Std.parseInt(el.att.index);
		}
		if (el.has.duration) {
			duration = Std.parseInt(el.att.duration);
		}
		if (el.has.name) {
			name = el.att.name;
		}
		if (el.has.tweenType) {
			tweenType = el.att.tweenType;
		}
		if (el.hasNode.Actionscript && el.node.Actionscript.hasNode.script) {
			actionScript = el.node.Actionscript.node.script.innerData;
		}

		if (el.hasNode.elements) {
			for (element in el.node.elements.elements) {
				elements.push(XFLElement.fromXML(this, element));
			}
		}
	}

	function get_next():XFLFrame {
		return layer.frames[frameArrayIndex + 1];
	}

	function get_firstSymbolInstance():XFLSymbolInstance {
		for (element in elements) {
			if (element.type == XFLElementType.SYMBOL_INSTANCE) {
				return cast element;
			}
		}
		return null;
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			index: index,
			duration: duration,
			tweenType: tweenType,
			actionScript: actionScript,
			elements: elements,
		});
	}
}

class XFLEdge extends XFLEntity {
	public var fillStyleIndex(default, null):Int;
	public var lineStyleIndex(default, null):Int;
	public var commands(default, null):Array<XFLPathCommand>;
	public var fillStyle(get, never):XFLFillStyle;
	public var lineStyle(get, never):XFLLineStyle;
	public var hasFillStyle(get, never):Bool;
	public var hasLineStyle(get, never):Bool;
	public var shape(get, never):XFLShape;

	public function parseXML(el:Access) {
		super.parseXML(el);
		fillStyleIndex = -1;
		lineStyleIndex = -1;
		commands = [];
		if (el.has.fillStyle0) {
			fillStyleIndex = Std.parseInt(el.att.fillStyle0) - 1;
		}
		if (el.has.fillStyle1) {
			fillStyleIndex = Std.parseInt(el.att.fillStyle1) - 1;
		}
		if (el.has.strokeStyle) {
			lineStyleIndex = Std.parseInt(el.att.strokeStyle) - 1;
		}
		for (c in new XFLEdgeIterator(el.att.edges)) {
			commands.push(c);
		}
	}

	private function get_fillStyle():XFLFillStyle {
		return shape.fills[fillStyleIndex];
	}

	private function get_lineStyle():XFLLineStyle {
		return shape.strokes[lineStyleIndex];
	}

	private function get_hasFillStyle():Bool {
		return fillStyleIndex != -1;
	}

	private function get_hasLineStyle():Bool {
		return lineStyleIndex != -1;
	}

	private function get_shape():XFLShape {
		return cast this._parent;
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			fillStyleIndex: fillStyleIndex,
			lineStyleIndex: lineStyleIndex,
			commands: commands,
		});
	}
}

class XFLElement extends XFLEntity {
	public var type:XFLElementType;
	public var matrix:XFLMatrix;
	public var origin:XFLPoint;
	public var filters:Array<XFLFilter>;
	public var colorTransform:XFLColorTransform;
	public var frame(get, never):XFLFrame;

	public function parseXML(el:Access) {
		super.parseXML(el);

		if (el.hasNode.matrix) {
			matrix = XFLMatrix.fromXML(el.node.matrix.node.Matrix);
		}
		if (el.hasNode.transformationPoint) {
			origin = XFLPoint.fromXML(el.node.transformationPoint.node.Point);
		}
		if (el.hasNode.color) {
			colorTransform = XFLColorTransform.fromXML(el.node.color.node.Color);
		}
		if (el.hasNode.filters) {
			filters = [];
			for (filterEl in el.node.filters.elements) {
				if (filterEl.has.isEnabled && filterEl.att.isEnabled == "false")
					continue;
				filters.push(new XFLFilter(this, filterEl));
			}
		}
	}

	private function get_frame():XFLFrame {
		return cast this._parent;
	}

	public static function fromXML(parent:XFLEntity, el:Access):XFLElement {
		switch (el.name) {
			case "DOMShape":
				return new XFLShape(parent, el);
			case "DOMSymbolInstance", "DOMComponentInstance":
				return new XFLSymbolInstance(parent, el);
			case "DOMGroup":
				return new XFLGroup(parent, el);
			case "DOMBitmapInstance":
				return new XFLBitmapInstance(parent, el);
			case "DOMStaticText", "DOMDynamicText", "DOMInputText":
				return new XFLTextField(parent, el);
			default:
				throw "Unknown element type: " + el.name;
		}
		return null;
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			type: type,
			matrix: matrix,
			origin: origin,
			filters: filters,
			colorTransform: colorTransform,
		});
	}
}

class XFLShape extends XFLElement {
	public var fills:Array<XFLFillStyle>;
	public var strokes:Array<XFLLineStyle>;
	public var edges:Array<XFLEdge>;

	public function parseXML(el:Access) {
		super.parseXML(el);
		type = SHAPE;

		fills = [];
		strokes = [];
		edges = [];

		if (el.hasNode.fills) {
			for (fillStyle in el.node.fills.elements) {
				fills[Std.parseInt(fillStyle.att.index) - 1] = new XFLFillStyle(this, fillStyle);
			}
		}
		if (el.hasNode.strokes) {
			for (stroke in el.node.strokes.elements) {
				var lineStyle = new Access(stroke.x.firstElement());
				strokes[Std.parseInt(stroke.att.index) - 1] = new XFLLineStyle(this, lineStyle);
			}
		}
		if (el.hasNode.edges) {
			for (edge in el.node.edges.elements) {
				if (edge.has.edges) {
					edges.push(new XFLEdge(this, edge));
				}
			}
		}
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			fills: fills,
			strokes: strokes,
			edges: edges,
		});
	}
}

class XFLInstance extends XFLElement {
	public var libraryItemName:String;

	public function parseXML(el:Access) {
		super.parseXML(el);

		this.libraryItemName = el.att.libraryItemName;
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			libraryItemName: libraryItemName,
		});
	}
}

class XFLGroup extends XFLElement {
	public var elements:Array<XFLElement>;

	public function parseXML(el:Access) {
		super.parseXML(el);
		type = GROUP;
		matrix.identity(); // weird.

		elements = [];
		for (element in el.node.members.elements) {
			elements.push(XFLElement.fromXML(this, element));
		}
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			elements: elements,
		});
	}
}

class XFLSymbolInstance extends XFLInstance {
	public var symbol(get, never):XFLSymbol;
	public var name:String;
	public var symbolType:XFLSymbolType;
	public var firstFrame:Int;
	public var lastFrame:Int;
	public var loop:XFLSymbolLoop;
	public var visible:Bool = true;
	public var cacheAsBitmap:Bool = false;
	public var exportAsBitmap:Bool = false;
	public var blendMode:XFLBlendMode = NORMAL;
	public var opaqueBackground:String;
	public var metaData:Map<String, Dynamic>;

	public function parseXML(el:Access) {
		super.parseXML(el);
		type = SYMBOL_INSTANCE;
		if (el.has.name) {
			name = el.att.name;
		}
		if (el.has.symbolType) {
			switch el.att.symbolType {
				case "button":
					symbolType = BUTTON;
				case "graphic":
					symbolType = GRAPHIC;
					firstFrame = el.has.firstFrame ? Std.parseInt(el.att.firstFrame) : 0;
					lastFrame = el.has.lastFrame ? Std.parseInt(el.att.lastFrame) : -1;
					switch el.att.loop {
						case "loop":
							loop = LOOP;
						case "play once":
							loop = PLAY_ONCE;
						case "single frame":
							loop = SINGLE_FRAME;
						case "play once reverse":
							loop = PLAY_ONCE_REVERSE;
						case "loop reverse":
							loop = LOOP_REVERSE;
					}
				case "movieclip":
					symbolType = MOVIE_CLIP;
				default:
					throw "Unknown symbol type: " + el.att.symbolType;
			}
		} else {
			symbolType = MOVIE_CLIP;
		}
		if (el.has.isVisible) {
			visible = el.att.isVisible != "false";
		}
		if (el.has.cacheAsBitmap) {
			cacheAsBitmap = el.att.cacheAsBitmap == "true";
		}
		if (el.has.exportAsBitmap) {
			exportAsBitmap = el.att.exportAsBitmap == "true";
		}
		if (el.has.blendMode) {
			switch (el.att.blendMode) {
				case "normal":
					blendMode = NORMAL;
				case "layer":
					blendMode = LAYER;
				case "darken":
					blendMode = DARKEN;
				case "multiply":
					blendMode = MULTIPLY;
				case "lighten":
					blendMode = LIGHTEN;
				case "screen":
					blendMode = SCREEN;
				case "overlay":
					blendMode = OVERLAY;
				case "hardlight":
					blendMode = HARDLIGHT;
				case "add":
					blendMode = ADD;
				case "subtract":
					blendMode = SUBTRACT;
				case "difference":
					blendMode = DIFFERENCE;
				case "invert":
					blendMode = INVERT;
				case "alpha":
					blendMode = ALPHA;
				case "erase":
					blendMode = ERASE;
				default:
					throw "Unknown blend mode: " + el.att.blendMode;
			};
		}
		if (el.hasNode.MatteColor) {
			opaqueBackground = el.node.MatteColor.att.color;
		}
		if (el.name == "DOMComponentInstance" && el.hasNode.parametersAsXML) {
			metaData = [];
			var parametersXml = Xml.parse(el.node.parametersAsXML.innerData);
			for (param in parametersXml.elements()) {
				var p = new Access(param);
				var name = p.node.Inspectable.att.name;
				var value = p.node.Inspectable.att.defaultValue;
				var type = p.node.Inspectable.att.type;
				metaData.set(name, value);
			}
		}
	}

	private function get_symbol():XFLSymbol {
		return document.symbols.get(libraryItemName);
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			symbolType: symbolType,
			firstFrame: firstFrame,
			lastFrame: lastFrame,
			loop: loop,
		});
	}
}

class XFLBitmapInstance extends XFLInstance {
	public var bitmap(get, never):XFLBitmap;

	public function parseXML(el:Access) {
		super.parseXML(el);
		type = BITMAP_INSTANCE;
	}

	private function get_bitmap():XFLBitmap {
		return document.bitmaps.get(libraryItemName);
	}
}

class XFLTextFormat {
	public var size:Float = 12.0;
	public var alignment:String = "left";
	public var indent:Null<Float> = null;
	public var leftMargin:Null<Float> = null;
	public var rightMargin:Null<Float> = null;
	public var letterSpacing:Null<Float> = null;
	public var lineSpacing:Null<Float> = null;
	public var lineHeight:Null<Float> = null;
	public var font:String = "ArialMT";
	public var color:String = "#000000";
	public var kerning:Bool = true;
	public var beginIndex:Int = -1;
	public var endIndex:Int = -1;

	public function new() {}
}

class XFLTextField extends XFLElement {
	public var selectable:Bool;
	public var textFieldType:XFLTextFieldType;
	public var width:Float;
	public var height:Float;
	public var wrap:Bool;
	public var password:Bool;
	public var multiline:Bool;
	public var text:String;
	public var textFormats:Array<XFLTextFormat> = [];
	public var defaultTextFormat(get, never):Null<XFLTextFormat>;

	public function parseXML(el:Access) {
		super.parseXML(el);

		type = TEXT_FIELD;
		selectable = el.has.isSelectable && el.att.isSelectable == "true";
		width = Std.parseFloat(el.att.width);
		height = Std.parseFloat(el.att.height);
		password = false;
		multiline = false;
		wrap = true;

		switch el.name {
			case "DOMStaticText":
				textFieldType = STATIC;
				multiline = true;
			case "DOMDynamicText":
				textFieldType = DYNAMIC;
			case "DOMInputText":
				textFieldType = INPUT;
			default:
				throw "Unknown text field type: " + el.name;
		}

		if (el.has.lineType) {
			switch el.att.lineType {
				case "singleline":
					multiline = false;
				case "multiline":
					multiline = true;
				case "multiline no wrap":
					multiline = true;
					wrap = false;
				case "password":
					password = true;
				default:
					throw "Unknown line type: " + el.att.lineType;
			}
		}

		var allText = "";
		var textFormat;
		if (el.hasNode.textRuns) {
			for (textRun in el.node.textRuns.nodes.DOMTextRun) {
				var text = ~/\r/g.replace(textRun.node.characters.innerData, "\n");
				textFormat = new XFLTextFormat();
				var textAttrs = textRun.node.textAttrs.node.DOMTextAttrs;
				textFormat.alignment = textAttrs.has.alignment ? textAttrs.att.alignment : "left";
				textFormat.indent = textAttrs.has.indent ? Std.parseFloat(textAttrs.att.indent) : 0.0;
				textFormat.leftMargin = textAttrs.has.leftMargin ? Std.parseFloat(textAttrs.att.leftMargin) : 0.0;
				textFormat.rightMargin = textAttrs.has.rightMargin ? Std.parseFloat(textAttrs.att.rightMargin) : 0.0;
				textFormat.lineSpacing = textAttrs.has.lineSpacing ? Std.parseFloat(textAttrs.att.lineSpacing) : 0.0;
				textFormat.lineHeight = textAttrs.has.lineHeight ? Std.parseFloat(textAttrs.att.lineHeight) : 0.0;
				textFormat.font = textAttrs.has.face ? textAttrs.att.face : "ArialMT";
				textFormat.color = textAttrs.has.fillColor ? textAttrs.att.fillColor : "#000000";
				textFormat.size = textAttrs.has.size ? Std.parseFloat(textAttrs.att.size) : 12.0;
				if (textAttrs.has.autoKern && textAttrs.att.autoKern == "false") {
					textFormat.kerning = false;
				}
				textFormat.beginIndex = allText.length;
				textFormat.endIndex = allText.length + text.length;
				textFormats.push(textFormat);
				allText += text;
			}
		}
		this.text = allText;
	}

	public function get_defaultTextFormat():XFLTextFormat {
		return textFormats[textFormats.length - 1];
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			selectable: selectable,
			textFieldType: textFieldType,
			width: width,
			height: height,
			wrap: wrap,
			password: password,
			multiline: multiline,
			text: text,
			textFormats: textFormats,
		});
	}
}

class XFLFillStyle extends XFLEntity {
	public var fill:XFLFill;

	public function parseXML(el:Access) {
		super.parseXML(el);
		el = new Access(el.x.firstElement());
		switch (el.name) {
			case "SolidColor":
				fill = new XFLSolidFill(this, el);
			case "RadialGradient", "LinearGradient":
				fill = new XFLGradientFill(this, el);
			case "BitmapFill":
				fill = new XFLBitmapFill(this, el);
			default:
				throw "Unknown fill type: " + el.name;
		}
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			fill: fill,
		});
	}
}

class XFLSolidFill extends XFLFill {
	public var color:String;
	public var alpha:Float;

	public function parseXML(el:Access) {
		super.parseXML(el);
		color = el.has.color ? el.att.color : "#000000";
		alpha = el.has.alpha ? Std.parseFloat(el.att.alpha) : 1.0;
		type = SOLID_FILL;
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			color: color,
			alpha: alpha,
		});
	}
}

class XFLGradientFill extends XFLFill {
	public var matrix:XFLMatrix;
	public var ratio:Float;
	public var gradientType:XFLGradientType;
	public var spreadMethod:XFLSpreadMethod;
	public var interpolationMethod:XFLInterpolationMethod;
	public var entries:Array<XFLGradientEntry> = [];
	public var hash(get, never):String;

	public function parseXML(el:Access) {
		super.parseXML(el);
		type = GRADIENT_FILL;
		gradientType = el.name == "LinearGradient" ? LINEAR : RADIAL;
		matrix = el.hasNode.matrix ? XFLMatrix.fromXML(el.node.matrix.node.Matrix) : new XFLMatrix();
		spreadMethod = el.has.spreadMethod ? switch (el.att.spreadMethod) {
			case "pad": PAD;
			case "reflect": REFLECT;
			case "repeat": REPEAT;
			default: throw "Unknown spread method: " + el.att.spreadMethod;
		} : PAD;
		interpolationMethod = el.has.interpolationMethod ? switch (el.att.interpolationMethod) {
			case "RGB": RGB;
			case "linearRGB": LINEAR_RGB;
			default: throw "Unknown interpolation method: " + el.att.interpolationMethod;
		} : RGB;
		for (entry in el.nodes.GradientEntry) {
			entries.push(new XFLGradientEntry(this, entry));
		}
	}

	private function get_hash():String {
		return Md5.encode(type + " " + matrix.a + " " + matrix.b + " " + matrix.c + " " + matrix.d + " " + matrix.tx + " " + matrix.ty + " " + ratio + " "
			+ entries.map((entry) -> entry.hash).join(" "));
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			matrix: matrix,
			ratio: ratio,
			gradientType: gradientType,
			spreadMethod: spreadMethod,
			interpolationMethod: interpolationMethod,
			entries: entries,
		});
	}
}

class XFLGradientEntry extends XFLEntity {
	public var color:String;
	public var alpha:Float;
	public var ratio:Float;
	public var hash(get, never):String;

	public function parseXML(el:Access) {
		super.parseXML(el);
		color = el.has.color ? el.att.color : "#000000";
		alpha = el.has.alpha ? Std.parseFloat(el.att.alpha) : 1.0;
		ratio = el.has.ratio ? Std.parseFloat(el.att.ratio) : 0.0;
	}

	private function get_hash():String {
		return Md5.encode(color + " " + alpha + " " + ratio);
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			color: color,
			alpha: alpha,
			ratio: ratio,
		});
	}
}

class XFLBitmapFill extends XFLFill {
	public var matrix:XFLMatrix;
	public var bitmapPath:String;
	public var hash(get, never):String;
	public var bitmap(get, never):XFLBitmap;
	public var fillStyle(get, never):XFLFillStyle;

	public function parseXML(el:Access) {
		super.parseXML(el);
		if (el.hasNode.matrix) {
			matrix = XFLMatrix.fromXML(el.node.matrix.node.Matrix);
			matrix.a /= 20;
			matrix.b /= 20;
			matrix.c /= 20;
			matrix.d /= 20;
		}
		bitmapPath = el.has.bitmapPath ? el.att.bitmapPath : "";
		type = BITMAP_FILL;
	}

	private function get_hash():String {
		return Md5.encode(bitmapPath + " " + matrix.a + " " + matrix.b + " " + matrix.c + " " + matrix.d + " " + matrix.tx + " " + matrix.ty);
	}

	private function get_bitmap():XFLBitmap {
		return document.bitmaps.get(bitmapPath);
	}

	private function get_fillStyle():XFLFillStyle {
		return cast this._parent;
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			matrix: matrix,
			bitmapPath: bitmapPath,
		});
	}
}

class XFLFill extends XFLEntity {
	public var type:XFLFillType;

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			type: type,
		});
	}
}

class XFLLineStyle extends XFLEntity {
	public var type:XFLStrokeType;
	public var fill:XFLFillStyle;
	public var scaleMode:XFLLineScaleMode;
	public var caps:XFLCapsStyle;
	public var joints:XFLJointsStyle;
	public var weight:Float;
	public var miterLimit:Float;

	public function parseXML(el:Access) {
		super.parseXML(el);
		switch (el.name) {
			case "SolidStroke":
				type = SOLID_STROKE;
			case "DashedStroke":
				type = DASHED_STROKE;
			case "HatchedStroke":
				type = HATCHED_STROKE;
			case "StippleStroke":
				type = STIPPLE_STROKE;
			case "RaggedStroke":
				type = RAGGED_STROKE;
			case "DottedStroke":
				type = DOTTED_STROKE;
		}
		if (el.has.scaleMode) {
			switch (el.att.scaleMode) {
				case "none":
					scaleMode = NONE;
				case "normal":
					scaleMode = NORMAL;
				case "horizontal":
					scaleMode = HORIZONTAL;
				case "vertical":
					scaleMode = VERTICAL;
			}
		} else {
			scaleMode = NORMAL;
		}
		if (el.has.caps) {
			switch (el.att.caps) {
				case "none":
					caps = NONE;
				case "round":
					caps = ROUND;
				case "square":
					caps = SQUARE;
			}
		} else {
			caps = ROUND;
		}
		if (el.has.joints) {
			switch (el.att.joints) {
				case "miter":
					joints = MITER;
				case "round":
					joints = ROUND;
				case "bevel":
					joints = BEVEL;
			}
		} else {
			joints = ROUND;
		}
		weight = el.has.weight ? Std.parseFloat(el.att.weight) : 1.0;
		miterLimit = el.has.miterLimit && joints == MITER ? Std.parseFloat(el.att.miterLimit) : 4.0;
		fill = new XFLFillStyle(this, el.node.fill);
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			type: type,
			scaleMode: scaleMode,
			caps: caps,
			joints: joints,
			weight: weight,
			miterLimit: miterLimit,
			fill: fill,
		});
	}
}

class XFLFilter extends XFLEntity {
	public var type:XFLFilterType;
	public var params:Map<String, Dynamic>;
	public var hash(get, never):String;

	public function new(element:XFLElement, el:Access) {
		super(element, el);
		type = switch el.name {
			case "BlurFilter":
				BLUR;
			case "DropShadowFilter":
				DROP_SHADOW;
			case "GlowFilter":
				GLOW;
			case "BevelFilter":
				BEVEL;
			case "GradientGlowFilter":
				GRADIENT_GLOW;
			case "GradientBevelFilter":
				GRADIENT_BEVEL;
			case "AdjustColorFilter":
				ADJUST_COLOR;
			default:
				throw "Unknown filter type: " + el.name;
		}
		params = new Map<String, Dynamic>();
		for (key in el.x.attributes()) {
			var value:Dynamic = el.x.get(key);
			try {
				value = Json.parse(value);
			} catch (e) {}
			params.set(key, value);
		}

		if (el.hasNode.GradientEntry) {
			var entries:Array<XFLGradientEntry> = [];
			for (entry in el.nodes.GradientEntry) {
				entries.push(new XFLGradientEntry(this, entry));
			}
			params.set("entries", entries);
		}
	}

	private function get_hash():String {
		return Md5.encode(type + " " + params.toString());
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			type: type,
			params: params,
		});
	}
}

class XFLMatrix {
	public var a:Float;
	public var b:Float;
	public var c:Float;
	public var d:Float;
	public var tx:Float;
	public var ty:Float;
	public var isIdentity(get, never):Bool;

	static public var empty:XFLMatrix = new XFLMatrix();

	public function new(a:Float = 1, b:Float = 0, c:Float = 0, d:Float = 1, tx:Float = 0, ty:Float = 0) {
		this.a = a;
		this.b = b;
		this.c = c;
		this.d = d;
		this.tx = tx;
		this.ty = ty;
	}

	public function clone():XFLMatrix {
		return new XFLMatrix(a, b, c, d, tx, ty);
	}

	public function identity():XFLMatrix {
		a = 1;
		b = 0;
		c = 0;
		d = 1;
		tx = 0;
		ty = 0;
		return this;
	}

	public function invert():XFLMatrix {
		var norm = a * d - b * c;
		if (norm == 0) {
			a = b = c = d = 0;
			tx = -tx;
			ty = -ty;
		} else {
			norm = 1.0 / norm;
			var a1 = d * norm;
			d = a * norm;
			a = a1;
			b *= -norm;
			c *= -norm;
			var tx1 = -a * tx - c * ty;
			ty = -b * tx - d * ty;
			tx = tx1;
		}
		return this;
	}

	public function get_isIdentity():Bool {
		return a == 1 && b == 0 && c == 0 && d == 1 && tx == 0 && ty == 0;
	}

	static public function fromXML(el:Access):XFLMatrix {
		var matrix = new XFLMatrix();
		matrix.a = el.has.a ? Std.parseFloat(el.att.a) : 1.0;
		matrix.b = el.has.b ? Std.parseFloat(el.att.b) : 0.0;
		matrix.c = el.has.c ? Std.parseFloat(el.att.c) : 0.0;
		matrix.d = el.has.d ? Std.parseFloat(el.att.d) : 1.0;
		matrix.tx = el.has.tx ? Std.parseFloat(el.att.tx) : 0.0;
		matrix.ty = el.has.ty ? Std.parseFloat(el.att.ty) : 0.0;
		return matrix;
	}

	public function toJSON() {
		return [a, b, c, d, tx, ty,];
	}
}

class XFLRectangle {
	public var x:Float = 0.0;
	public var y:Float = 0.0;
	public var width:Float = 0.0;
	public var height:Float = 0.0;

	public function new(x:Float = 0, y:Float = 0, width:Float = 0, height:Float = 0) {
		this.x = x;
		this.y = y;
		this.width = width;
		this.height = height;
	}

	public function toJSON() {
		return [x, y, width, height];
	}
}

class XFLPoint {
	public var x:Float = 0.0;
	public var y:Float = 0.0;

	public function new(x:Float = 0, y:Float = 0) {
		this.x = x;
		this.y = y;
	}

	static public function fromXML(el:Access):XFLPoint {
		var point = new XFLPoint();
		point.x = el.has.x ? Std.parseFloat(el.att.x) : 0.0;
		point.y = el.has.y ? Std.parseFloat(el.att.y) : 0.0;
		return point;
	}

	public function toJSON() {
		return [x, y,];
	}
}

class XFLColorTransform {
	public var alphaMultiplier:Float = 1;
	public var redMultiplier:Float = 1;
	public var greenMultiplier:Float = 1;
	public var blueMultiplier:Float = 1;
	public var alphaOffset:Int = 0;
	public var redOffset:Int = 0;
	public var greenOffset:Int = 0;
	public var blueOffset:Int = 0;
	public var hash(get, never):String;

	static public var empty:XFLColorTransform = new XFLColorTransform();

	public function new() {}

	static public function fromTint(tintColor:String, tintMultiplier:Float):XFLColorTransform {
		var color = tintColor == null ? 0 : Utils.hexStringToInt(tintColor);
		var r = (color >> 16) & 0xFF;
		var g = (color >> 8) & 0xFF;
		var b = color & 0xFF;
		var ct = new XFLColorTransform();
		ct.redMultiplier = 1 - tintMultiplier;
		ct.greenMultiplier = 1 - tintMultiplier;
		ct.blueMultiplier = 1 - tintMultiplier;
		ct.redOffset = Std.int(r * tintMultiplier);
		ct.greenOffset = Std.int(g * tintMultiplier);
		ct.blueOffset = Std.int(b * tintMultiplier);
		return ct;
	}

	static public function fromColor(color:String, alpha:Float = 1.0):XFLColorTransform {
		var color = Utils.hexStringToInt(color);
		var r = (color >> 16) & 0xFF;
		var g = (color >> 8) & 0xFF;
		var b = color & 0xFF;
		var ct = new XFLColorTransform();
		ct.alphaMultiplier = alpha;
		ct.redOffset = Std.int(r);
		ct.greenOffset = Std.int(g);
		ct.blueOffset = Std.int(b);
		return ct;
	}

	static public function fromXML(el:Access):XFLColorTransform {
		if (el.has.tintMultiplier || el.has.tintColor) {
			var tintColor = el.has.tintColor ? el.att.tintColor : "#000000";
			var tintMultiplier = el.has.tintMultiplier ? Std.parseFloat(el.att.tintMultiplier) : 1.0;
			return fromTint(tintColor, tintMultiplier);
		}
		var ct = new XFLColorTransform();
		ct.alphaMultiplier = el.has.alphaMultiplier ? Std.parseFloat(el.att.alphaMultiplier) : 1.0;
		ct.redMultiplier = el.has.redMultiplier ? Std.parseFloat(el.att.redMultiplier) : 1.0;
		ct.greenMultiplier = el.has.greenMultiplier ? Std.parseFloat(el.att.greenMultiplier) : 1.0;
		ct.blueMultiplier = el.has.blueMultiplier ? Std.parseFloat(el.att.blueMultiplier) : 1.0;
		ct.alphaOffset = el.has.alphaOffset ? Std.parseInt(el.att.alphaOffset) : 0;
		ct.redOffset = el.has.redOffset ? Std.parseInt(el.att.redOffset) : 0;
		ct.greenOffset = el.has.greenOffset ? Std.parseInt(el.att.greenOffset) : 0;
		ct.blueOffset = el.has.blueOffset ? Std.parseInt(el.att.blueOffset) : 0;
		return ct;
	}

	private function get_hash():String {
		return Md5.encode(alphaMultiplier + " " + redMultiplier + " " + greenMultiplier + " " + blueMultiplier + " " + alphaOffset + " " + redOffset + " "
			+ greenOffset + " " + blueOffset);
	}

	public function toJSON() {
		return [
			alphaMultiplier,
			redMultiplier,
			greenMultiplier,
			blueMultiplier,
			alphaOffset,
			redOffset,
			greenOffset,
			blueOffset,
		];
	}
}

class XFLEdgeIterator {
	var input:String;
	var i:Int = 0;
	var numCommands:Int = 0;

	public function new(input:String) {
		this.input = input;
	}

	public function hasNext():Bool {
		skipUntilCommand();
		return i < input.length;
	}

	private static function flush(buffer:String, values:Array<Float>) {
		if (buffer.length == 0)
			return;
		if (buffer.charAt(0) == "#") {
			values.push(Utils.parseXflFixed(buffer) / 20.0);
		} else {
			values.push(Std.parseFloat(buffer) / 20.0);
		}
	}

	public function next():XFLPathCommand {
		skipUntilCommand();

		var typeChar = input.charAt(i++);
		var values:Array<Float> = [];
		var buffer = "";

		while (i < input.length && !isCommandChar(input.charAt(i))) {
			var ch = input.charAt(i);

			if (ch == " ") {
				flush(buffer, values);
				buffer = "";
			} else {
				buffer += ch;
			}

			i++;
		}

		flush(buffer, values);

		var type:XFLPathCommandType = switch typeChar {
			case "|", "/": LINE_TO;
			case "!": MOVE_TO;
			case "[": CURVE_TO;
			default:
				throw "Unknown path command type: " + typeChar;
		}

		if (numCommands > 0 && type == MOVE_TO) {
			return next();
		}

		numCommands++;

		return {
			type: type,
			values: values
		};
	}

	inline private function skipUntilCommand() {
		while (i < input.length && !isCommandChar(input.charAt(i))) {
			i++;
		}
	}

	private static function isCommandChar(c:String):Bool {
		return c == "!" || c == "[" || c == "|" || c == "/";
	}
}

typedef XFLPathCommand = {
	var type:XFLPathCommandType;
	var values:Array<Float>;
}

typedef ExportSettings = {
	var ?outputDir:String;
	var ?media:Bool;
	var ?json:Bool;
	var ?svg:SVGSerializer.SVGSerializerSettings;
}

enum XFLTextFieldType {
	STATIC;
	DYNAMIC;
	INPUT;
}

enum XFLFilterType {
	BLUR;
	DROP_SHADOW;
	GLOW;
	BEVEL;
	GRADIENT_GLOW;
	GRADIENT_BEVEL;
	ADJUST_COLOR;
}

enum XFLPathCommandType {
	MOVE_TO;
	LINE_TO;
	CURVE_TO;
}

enum XFLElementType {
	SHAPE;
	GROUP;
	SYMBOL_INSTANCE;
	BITMAP_INSTANCE;
	TEXT_FIELD;
}

enum XFLSymbolType {
	MOVIE_CLIP;
	GRAPHIC;
	BUTTON;
}

enum XFLSymbolLoop {
	LOOP;
	PLAY_ONCE;
	SINGLE_FRAME;
	PLAY_ONCE_REVERSE;
	LOOP_REVERSE;
}

enum XFLStrokeType {
	SOLID_STROKE;
	DASHED_STROKE;
	HATCHED_STROKE;
	STIPPLE_STROKE;
	RAGGED_STROKE;
	DOTTED_STROKE;
}

enum XFLLineScaleMode {
	NONE;
	NORMAL;
	HORIZONTAL;
	VERTICAL;
}

enum XFLJointsStyle {
	MITER;
	ROUND;
	BEVEL;
}

enum XFLCapsStyle {
	NONE;
	ROUND;
	SQUARE;
}

enum XFLFillType {
	SOLID_FILL;
	GRADIENT_FILL;
	BITMAP_FILL;
}

enum XFLGradientType {
	LINEAR;
	RADIAL;
}

enum XFLSpreadMethod {
	PAD;
	REFLECT;
	REPEAT;
}

enum XFLInterpolationMethod {
	RGB;
	LINEAR_RGB;
}

enum XFLMediaType {
	SOUND;
	BITMAP;
	FONT;
}

enum XFLLayerType {
	NONE;
	FOLDER;
	MASK;
}

enum XFLBlendMode {
	NORMAL;
	LAYER;
	DARKEN;
	MULTIPLY;
	LIGHTEN;
	SCREEN;
	OVERLAY;
	HARDLIGHT;
	ADD;
	SUBTRACT;
	DIFFERENCE;
	INVERT;
	ALPHA;
	ERASE;
}
