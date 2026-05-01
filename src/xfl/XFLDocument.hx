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

typedef XFLNamedEntity = {
	name:String
};

class XFLCollection<T:XFLNamedEntity> extends OrderedStringMap<T> {
	public function new() {
		super();
	}

	override public function toJSON() {
		return this.toArray();
	}
}

class XFLImporter {
	public var document:XFLDocument;
	public var dir:String;
	public var libraryDir:String;
	public var binDir:String;
	public var domDocumentPath:String;
	public var publishSettingsPath:String;
	public var excludeHiddenLayers:Bool;

	public function new(path) {
		dir = Path.directory(path);
		domDocumentPath = Path.join([dir, "DOMDocument.xml"]);
		libraryDir = Path.join([dir, "LIBRARY"]);
		publishSettingsPath = Path.join([dir, "PublishSettings.xml"]);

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
		var domEl = new Access(Xml.parse(content).firstElement());

		document = new XFLDocument();
		document.width = Std.parseInt(domEl.att.width);
		document.height = Std.parseInt(domEl.att.height);
		document.frameRate = Std.parseInt(domEl.att.frameRate);

		if (domEl.hasNode.media) {
			for (mediaEl in domEl.node.media.elements) {
				var media = parseMedia(mediaEl);
				document.media.add(media);
			}
		}

		if (domEl.hasNode.fonts) {
			for (font in domEl.node.fonts.elements) {
				document.fonts.add(parseFont(font));
			}
		}

		if (domEl.hasNode.timelines) {
			for (timeline in domEl.node.timelines.elements) {
				document.timelines.add(parseTimeline(timeline));
			}
		}

		if (domEl.hasNode.symbols) {
			for (symbol in domEl.node.symbols.elements) {
				document.symbols.add(parseSymbol(symbol));
			}
		}
	}

	function exists(href:String):Bool {
		return FileSystem.exists(Path.join([dir, href]));
	}

	public function recoverMedia(saveDocument:Bool) {
		var recoverDir = Path.join([libraryDir, "recoverMedia"]);
		FileSystem.createDirectory(recoverDir);
		var changed = false;

		for (media in document.media) {
			var externalFileExists = exists(media.externalFileHref);
			if (!externalFileExists) {
				var binDataExists = exists(Path.join(["bin", media.binDataHref]));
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

				var mediaEl:Access = cast media._src;
				mediaEl.att.sourceExternalFilepath = "./" + Utils.relativePath(dir, recoverFilePath);
				changed = true;
			}
		}

		if (saveDocument && changed) {
			File.copy(domDocumentPath, domDocumentPath + "_" + Std.string(Date.now().getTime()) + ".bak");
			File.saveContent(domDocumentPath, cast(_src, Access).x.toString());
		}
	}

	public function new() {}

	function parseMedia(el:Access):XFLMedia {
		var media:XFLMedia;
		switch (mediaEl.name) {
			case "DOMSoundItem":
				media = parseSound(mediaEl);
			case "DOMBitmapItem":
				media = parseBitmap(mediaEl);
			default:
		}
		media.name = el.att.name;
		media.href = el.att.name;
		media.externalFileHref = el.att.sourceExternalFilepath;
		media.externalFileSize = el.has.externalFileSize ? Std.parseInt(el.att.externalFileSize) : 0;
		media.dateModified = Std.parseInt(el.att.sourceLastImported);

		if (el.has.soundDataHRef) {
			media.binDataHref = el.att.soundDataHRef;
		} else if (el.has.bitmapDataHRef) {
			media.binDataHref = el.att.bitmapDataHRef;
		}
	}

	function parseSound(el:Access):XFLSound {
		var sound = new XFLSound();
		var format = el.att.format;
		var split = format.toLowerCase().split(" ");
		sound.sampleCount = Std.parseInt(el.att.sampleCount);
		sound.sampleRate = Std.parseInt(split[0]) * 1000;
		sound.bitsPerSample = Std.parseInt(split[1]);
		sound.channelCount = split[2] == "stereo" ? 2 : 1;
		sound.dataLength = Std.parseInt(el.att.dataLength);
		sound.isMP3 = el.has.cacheFormat; // appears to only be an attribute for MP3s
		document.sounds.add(sound);
		return sound;
	}

	function parseBitmap(el:Access):XFLBitmap {
		var bitmap = new XFLBitmap();
		bitmap.width = Math.round(Std.parseInt(el.att.frameRight) / 20);
		bitmap.height = Math.round(Std.parseInt(el.att.frameBottom) / 20);
		bitmap.isJPEG = el.has.isJPEG && el.att.isJPEG == "true";
		document.bitmaps.add(bitmap);
		return bitmap;
	}

	function parseFont(el:Access):XFLFont {
		var font = new XFLFont();
		font.name = el.att.name;
		return font;
	}

	function parseSymbol(el:Access):XFLSymbol {
		var symbol = new XFLSymbol();
		symbol.href = el.att.href;
		var path = Path.join([libraryDir, symbol.href]);
		var content = File.getContent(path);
		var root = new Access(Xml.parse(content).firstElement());
		symbol.name = root.att.name;
		symbol.timeline = parseTimeline(root.node.timeline.x.firstElement());
		if (el.has.scaleGridLeft) {
			var left = Std.parseFloat(el.att.scaleGridLeft);
			var top = Std.parseFloat(el.att.scaleGridTop);
			var right = Std.parseFloat(el.att.scaleGridRight);
			var bottom = Std.parseFloat(el.att.scaleGridBottom);
			scale9Grid = new XFLRectangle(left, top, right - left, bottom - top);
		}
		return symbol;
	}

	function parseTimeline(el:Access):XFLTimeline {
		var timeline = new XFLTimeline();
		timeline.name = el.att.name;
		if (el.hasNode.layers) {
			for (layer in el.node.layers.elements) {
				var xflLayer = parseLayer(el);
				xflLayer._parent = timeline;
				xflLayer.index = timeline.layers.length;
				timeline.layers.push(xflLayer);
				timeline.duration = Std.int(Math.max(timeline.duration, xflLayer.duration));
			}
		}
	}

	function parseLayer(el:Access):XFLLayer {
		var layer = new XFLLayer();
		layer.name = el.att.name;
		layer.visible = el.has.visible ? el.att.visible == "true" : true;

		if (el.has.parentLayerIndex) {
			layer.parentLayerIndex = Std.parseInt(el.att.parentLayerIndex);
		}

		if (el.has.layerType) {
			layer.layerType = switch (el.att.layerType) {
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
				var xflFrame = parseFrame(frame);
				xflFrame._parent = layer;
				xflFrame.index = layer.frames.length;
				layer.frames.push(xflFrame);
				layer.duration = Std.int(Math.max(layer.duration, xflFrame.index + xflFrame.duration));
			}
		}
	}

	function parseFrame(el:Access):XFLFrame {
		var frame = new XFLFrame();
		if (el.has.index) {
			frame.index = Std.parseInt(el.att.index);
		}
		if (el.has.duration) {
			frame.duration = Std.parseInt(el.att.duration);
		}
		if (el.has.name) {
			frame.name = el.att.name;
		}
		if (el.has.tweenType) {
			frame.tweenType = el.att.tweenType;
		}
		if (el.hasNode.Actionscript && el.node.Actionscript.hasNode.script) {
			frame.actionScript = el.node.Actionscript.node.script.innerData;
		}

		if (el.hasNode.elements) {
			for (element in el.node.elements.elements) {
				var xflElement = parseElement(element);
				xflElement._parent = frame;
				frame.elements.push(xflElement);
			}
		}
		return frame;
	}

	function parseElement(el:Access):XFLElement {
		var element:XFLElement;
		switch (el.name) {
			case "DOMShape":
				element = parseShape(el);
			case "DOMSymbolInstance", "DOMComponentInstance", "DOMBitmapInstance":
				element = parseInstance(el);
			case "DOMGroup":
				element = parseGroup(el);
			case "DOMStaticText", "DOMDynamicText", "DOMInputText":
				element = parseTextField(el);
			default:
				throw "Unknown element type: " + el.name;
		}
		if (el.hasNode.matrix) {
			element.matrix = parseMatrix(el.node.matrix.node.Matrix);
		}
		if (el.hasNode.transformationPoint) {
			element.origin = parsePoint(el.node.transformationPoint.node.Point);
		}
		if (el.hasNode.color) {
			element.colorTransform = parseColorTransform(el.node.color.node.Color);
		}
		if (el.hasNode.filters) {
			element.filters = [];
			for (filterEl in el.node.filters.elements) {
				if (filterEl.has.isEnabled && filterEl.att.isEnabled == "false")
					continue;
				var xflFilter = parseFilter(filterEl);
				element.filters.push(xflFilter);
			}
		}
	}

	function parseShape(el:Access):XFLShape {
		var shape = new XFLShape();
		if (el.has.fillStyle0) {
			shape.fillStyleIndex = Std.parseInt(el.att.fillStyle0) - 1;
		}
		if (el.has.fillStyle1) {
			shape.fillStyleIndex = Std.parseInt(el.att.fillStyle1) - 1;
		}
		if (el.has.strokeStyle) {
			shape.lineStyleIndex = Std.parseInt(el.att.strokeStyle) - 1;
		}
		for (c in new XFLEdgeIterator(el.att.edges)) {
			shape.commands.push(c);
		}
		return shape;
	}

	function parseInstance(el:Access):XFLInstance {
		var instance:XFLInstance = new XFLInstance();
		switch (el.name) {
			case "DOMSymbolInstance", "DOMComponentInstance":
				instance = parseSymbolInstance(el);
			case "DOMBitmapInstance":
				instance = parseBitmapInstance(el);
		}
		instance.libraryItemName = el.att.libraryItemName;
	}

	function parseSymbolInstance(el:Access):XFLSymbolInstance {
		var symbolInstance = new XFLSymbolInstance();
		if (el.has.name) {
			symbolInstance.name = el.att.name;
		}
		if (el.has.symbolType) {
			switch el.att.symbolType {
				case "button":
					symbolInstance.symbolType = BUTTON;
				case "graphic":
					symbolInstance.symbolType = GRAPHIC;
					symbolInstance.firstFrame = el.has.firstFrame ? Std.parseInt(el.att.firstFrame) : 0;
					symbolInstance.lastFrame = el.has.lastFrame ? Std.parseInt(el.att.lastFrame) : -1;
					switch el.att.loop {
						case "loop":
							symbolInstance.loop = LOOP;
						case "play once":
							symbolInstance.loop = PLAY_ONCE;
						case "single frame":
							symbolInstance.loop = SINGLE_FRAME;
						case "play once reverse":
							symbolInstance.loop = PLAY_ONCE_REVERSE;
						case "loop reverse":
							symbolInstance.loop = LOOP_REVERSE;
					}
				case "movieclip":
					symbolInstance.symbolType = MOVIE_CLIP;
				default:
					throw "Unknown symbol type: " + el.att.symbolType;
			}
		} else {
			symbolInstance.symbolType = MOVIE_CLIP;
		}
		if (el.has.isVisible) {
			symbolInstance.visible = el.att.isVisible != "false";
		}
		if (el.has.cacheAsBitmap) {
			symbolInstance.cacheAsBitmap = el.att.cacheAsBitmap == "true";
		}
		if (el.has.exportAsBitmap) {
			symbolInstance.exportAsBitmap = el.att.exportAsBitmap == "true";
		}
		if (el.has.blendMode) {
			switch (el.att.blendMode) {
				case "normal":
					symbolInstance.blendMode = NORMAL;
				case "layer":
					symbolInstance.blendMode = LAYER;
				case "darken":
					symbolInstance.blendMode = DARKEN;
				case "multiply":
					symbolInstance.blendMode = MULTIPLY;
				case "lighten":
					symbolInstance.blendMode = LIGHTEN;
				case "screen":
					symbolInstance.blendMode = SCREEN;
				case "overlay":
					symbolInstance.blendMode = OVERLAY;
				case "hardlight":
					symbolInstance.blendMode = HARDLIGHT;
				case "add":
					symbolInstance.blendMode = ADD;
				case "subtract":
					symbolInstance.blendMode = SUBTRACT;
				case "difference":
					symbolInstance.blendMode = DIFFERENCE;
				case "invert":
					symbolInstance.blendMode = INVERT;
				case "alpha":
					symbolInstance.blendMode = ALPHA;
				case "erase":
					symbolInstance.blendMode = ERASE;
				default:
					throw "Unknown blend mode: " + el.att.blendMode;
			};
		}
		if (el.hasNode.MatteColor) {
			symbolInstance.opaqueBackground = el.node.MatteColor.att.color;
		}
		if (el.name == "DOMComponentInstance" && el.hasNode.parametersAsXML) {
			symbolInstance.metaData = [];
			var parametersXml = Xml.parse(el.node.parametersAsXML.innerData);
			for (param in parametersXml.elements()) {
				var p = new Access(param);
				var name = p.node.Inspectable.att.name;
				var value = p.node.Inspectable.att.defaultValue;
				var type = p.node.Inspectable.att.type;
				symbolInstance.metaData.set(name, value);
			}
		}
		return symbolInstance;
	}

	function parseBitmapInstance(el:Access):XFLBitmapInstance {
		var bitmapInstance = new XFLBitmapInstance();
		return bitmapInstance;
	}

	function parseGroup(el:Access):XFLGroup {
		var group = new XFLGroup();
		for (element in el.node.members.elements) {
			var xflElement = parseElement(element);
			group.elements.push(xflElement);
		}
		group.matrix.identity();
		return group;
	}

	function parseTextField(el:Access):XFLTextField {
		var textField = new XFLTextField();
		textField.selectable = el.has.isSelectable && el.att.isSelectable == "true";
		textField.width = Std.parseFloat(el.att.width);
		textField.height = Std.parseFloat(el.att.height);
		textField.password = false;
		textField.multiline = false;
		textField.wrap = true;

		switch el.name {
			case "DOMStaticText":
				textField.textFieldType = STATIC;
				textField.multiline = true;
			case "DOMDynamicText":
				textField.textFieldType = DYNAMIC;
			case "DOMInputText":
				textField.textFieldType = INPUT;
			default:
				throw "Unknown text field type: " + el.name;
		}

		if (el.has.lineType) {
			switch el.att.lineType {
				case "singleline":
					textField.multiline = false;
				case "multiline":
					textField.multiline = true;
				case "multiline no wrap":
					textField.multiline = true;
					textField.wrap = false;
				case "password":
					textField.password = true;
				default:
					throw "Unknown line type: " + el.att.lineType;
			}
		}

		var allText = "";
		var textFormat:XFLTextFormat;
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
				textField.textFormats.push(textFormat);
				allText += text;
			}
		}
		textField.text = allText;
		return textField;
	}
}

class XFLDocument extends XFLEntity {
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

	public function exportSVG(exportDir:String, svgSettings:SVGSerializer.SVGSerializerSettings) {
		FileSystem.createDirectory(exportDir);
		var svg = new SVGSerializer(this, svgSettings);
		File.saveContent(Path.join([exportDir, "document.svg"]), svg.toString());
	}

	public function exportJSON(exportDir:String) {
		FileSystem.createDirectory(exportDir);
		var json = new JSONSerializer(this);
		File.saveContent(Path.join([exportDir, "document.json"]), json.toString());
	}

	function get_timeline():XFLTimeline {
		for (timeline in timelines) {
			return timeline;
		}
		return null;
	}

	public function getTimelineByName(name:String):XFLTimeline {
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

	public override function toJSON() {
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

	override public function get_document():XFLDocument {
		return this;
	}
}

class XFLDocumentJSON extends XFLDocument {
	public function new(path) {
		super();
	}
}

class XFLMedia extends XFLEntity {
	public var type:XFLMediaType;
	public var name:String;
	public var href:String;
	public var binDataHref:String;
	public var externalFileHref:String;
	public var externalFileSize:Int;
	public var dateModified:Int;

	public override function toJSON() {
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

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			width: width,
			height: height,
		});
	}
}

class XFLFont extends XFLEntity {
	public var name:String;

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			name: name,
		});
	}
}

class XFLSymbol extends XFLEntity {
	public var timeline:XFLTimeline;
	public var href:String;
	public var name:String;
	public var scale9Grid:XFLRectangle;

	public override function toJSON() {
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

	public function get_frames():Array<XFLFrame> {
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

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			name: name,
			layers: layers,
		});
	}
}

class XFLLayer extends XFLEntity {
	public var timeline(get, null):XFLTimeline;
	public var index:Int;
	public var name:String;
	public var frames:Array<XFLFrame> = [];
	public var visible:Bool;
	public var duration:Int = 0;
	public var layerType:XFLLayerType = NONE;
	public var parentLayerIndex:Int = -1;
	public var frameMap:Map<Int, XFLFrame>; // todo: generate on get
	public var parentLayer(get, never):XFLLayer;

	private inline function get_timeline():XFLTimeline {
		return cast _parent;
	}

	public function get_parentLayer():XFLLayer {
		return parentLayerIndex != -1 ? timeline.layers[parentLayerIndex] : null;
	}

	public function getFrameAt(index:Int):XFLFrame {
		return frameMap.get(index);
	}

	public override function toJSON() {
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

	public function get_next():XFLFrame {
		return layer.frames[frameArrayIndex + 1];
	}

	public function get_firstSymbolInstance():XFLSymbolInstance {
		for (element in elements) {
			if (element.type == XFLElementType.SYMBOL_INSTANCE) {
				return cast element;
			}
		}
		return null;
	}

	public override function toJSON() {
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
	public var fillStyleIndex(default, null):Int = -1;
	public var lineStyleIndex(default, null):Int = -1;
	public var commands(default, null):Array<XFLPathCommand> = [];
	public var fillStyle(get, never):XFLFillStyle;
	public var lineStyle(get, never):XFLLineStyle;
	public var hasFillStyle(get, never):Bool;
	public var hasLineStyle(get, never):Bool;
	public var shape(get, never):XFLShape;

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

	private inline function get_shape():XFLShape {
		return cast this._parent;
	}

	public override function toJSON() {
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

	private function get_frame():XFLFrame {
		return cast this._parent;
	}

	public override function toJSON() {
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
	public var fills:Array<XFLFillStyle> = [];
	public var strokes:Array<XFLLineStyle> = [];
	public var edges:Array<XFLEdge> = [];

	public function new() {
		type = SHAPE;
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

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			libraryItemName: libraryItemName,
		});
	}
}

class XFLGroup extends XFLElement {
	public var elements:Array<XFLElement> = [];

	public function new() {
		type = GROUP;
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
	public var firstFrame:Int = 0;
	public var lastFrame:Int = -1;
	public var loop:XFLSymbolLoop;
	public var visible:Bool = true;
	public var cacheAsBitmap:Bool = false;
	public var exportAsBitmap:Bool = false;
	public var blendMode:XFLBlendMode = NORMAL;
	public var opaqueBackground:String;
	public var metaData:Map<String, Dynamic>;

	public function new(parent:XFLEntity) {
		super(parent);
		type = SYMBOL_INSTANCE;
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

	public function new(parent:XFLEntity) {
		super(parent);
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

	public function new(parent:XFLEntity) {
		super(parent);
		type = TEXT_FIELD;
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

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			fill: fill,
		});
	}
}

class XFLSolidFill extends XFLFill {
	public var color:String;
	public var alpha:Float;

	public function new(parent:XFLEntity) {
		super(parent);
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

	public function new(parent:XFLEntity) {
		super(parent);
		type = GRADIENT_FILL;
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

	private function get_hash():String {
		return Md5.encode(color + " " + alpha + " " + ratio);
	}

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			color: color,
			alpha: alpha,
			ratio: ratio,
		});
	}
}

class XFLFill extends XFLEntity {
	public var type:XFLFillType;

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			type: type,
		});
	}
}

class XFLBitmapFill extends XFLFill {
	public var matrix:XFLMatrix;
	public var bitmapPath:String;
	public var hash(get, never):String;
	public var bitmap(get, never):XFLBitmap;
	public var fillStyle(get, never):XFLFillStyle;

	public function new() {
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

class XFLLineStyle extends XFLEntity {
	public var type:XFLStrokeType;
	public var fill:XFLFillStyle = new XFLFillStyle();
	public var scaleMode:XFLLineScaleMode = NORMAL;
	public var caps:XFLCapsStyle = ROUND;
	public var joints:XFLJointsStyle = ROUND;
	public var weight:Float = 1.0;
	public var miterLimit:Float = 4.0;

	public override function toJSON() {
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

	private function get_hash():String {
		return Md5.encode(type + " " + params.toString());
	}

	public override function toJSON() {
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

	public static function _fromXML(el:Access):XFLMatrix {
		var matrix = new XFLMatrix();
		matrix.a = el.has.a ? Std.parseFloat(el.att.a) : 1.0;
		matrix.b = el.has.b ? Std.parseFloat(el.att.b) : 0.0;
		matrix.c = el.has.c ? Std.parseFloat(el.att.c) : 0.0;
		matrix.d = el.has.d ? Std.parseFloat(el.att.d) : 1.0;
		matrix.tx = el.has.tx ? Std.parseFloat(el.att.tx) : 0.0;
		matrix.ty = el.has.ty ? Std.parseFloat(el.att.ty) : 0.0;
		return matrix;
	}

	public override function toJSON() {
		return [a, b, c, d, tx, ty];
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

	public override function toJSON() {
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

	public static function _fromXML(el:Access):XFLPoint {
		var point = new XFLPoint();
		point.x = el.has.x ? Std.parseFloat(el.att.x) : 0.0;
		point.y = el.has.y ? Std.parseFloat(el.att.y) : 0.0;
		return point;
	}

	public override function toJSON() {
		return [x, y];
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

	public static function _fromXML(el:Access):XFLColorTransform {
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

	public override function toJSON() {
		return [
			alphaMultiplier,
			redMultiplier,
			greenMultiplier,
			blueMultiplier,
			alphaOffset,
			redOffset,
			greenOffset,
			blueOffset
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
