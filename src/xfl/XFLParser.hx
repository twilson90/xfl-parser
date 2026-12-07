package xfl;

import haxe.Json;
import haxe.io.Bytes;
import haxe.io.Path;
import haxe.xml.Access;
import xfl.XFLDocument;
import xfl.text.Text2Shape;
import xfl.text.Font;

using StringTools;

#if sys
import sys.FileSystem;
import sys.io.File;
#end

typedef XFLParserSettings = {
	?cacheDir:String,
	?excludeHiddenLayers:Bool,
	?dummyBitmaps:Bool,
	?ignoreBitmaps:Bool,
	?ignoreSounds:Bool,
	?convertShapeTweensToKeyFrames:Bool,
	?convertClassicTweensToKeyFrames:Bool,
	?convertMotionTweensToKeyFrames:Bool,
	?convertStaticTextToShapes:Bool,
	?convertDynamicTextToShapes:Bool,
}

@:access(xfl.XFLDocument)
class XFLParser {
	private var _dir:String;
	private var _domDocumentPath:String;
	private var _publishSettingsPath:String;
	private var _document:XFLDocument;
	private var _domEl:Access;
	private var _symbolId:Int;
	private var _fontId:Int;
	private var _soundId:Int;
	private var _bitmapId:Int;
	private var _settings:XFLParserSettings;
	private var _itemPathMap:Map<String, XFLDefinition> = new Map();

	static private var lineRegEx = ~/\r\n|\r|\n/g;
	static private var whiteSpaceRegEx = ~/^[\s\t\n\r]+$/;
	static private var stopRegEx = ~/stop\(\);/g;
	static private var visibleRegEx = ~/_?visible\s*=\s*(true|false);?$/gm;

	public function new() {}

	public function parse(path:String, ?settings:XFLParserSettings):XFLDocument {
		#if sys
		_dir = Path.directory(path);
		_domDocumentPath = Path.join([_dir, "DOMDocument.xml"]);
		_publishSettingsPath = Path.join([_dir, "PublishSettings.xml"]);

		var publishSettingsContent = File.getContent(_publishSettingsPath);
		var publishSettingsEl = Xml.parse(publishSettingsContent);
		var el = new Access(publishSettingsEl.firstElement());

		var excludeHiddenLayers = false;
		for (profile in el.nodes.flash_profile) {
			if (profile.has.current && profile.att.current == "true") {
				var flash = profile.node.PublishFlashProperties;
				excludeHiddenLayers = flash.node.InvisibleLayer.innerData == "0";
				break;
			}
		}

		_settings = settings = {
			ignoreSounds: settings?.ignoreSounds ?? true,
			ignoreBitmaps: settings?.ignoreBitmaps ?? false,
			dummyBitmaps: settings?.dummyBitmaps ?? false,
			excludeHiddenLayers: settings?.excludeHiddenLayers ?? excludeHiddenLayers,
			convertShapeTweensToKeyFrames: settings?.convertShapeTweensToKeyFrames ?? true,
			convertClassicTweensToKeyFrames: settings?.convertClassicTweensToKeyFrames ?? false,
			convertMotionTweensToKeyFrames: settings?.convertMotionTweensToKeyFrames ?? false,
			convertStaticTextToShapes: settings?.convertStaticTextToShapes ?? true,
			convertDynamicTextToShapes: settings?.convertDynamicTextToShapes ?? false,
			cacheDir: settings?.cacheDir ?? getDefaultCacheDir(),
		};

		if (!FileSystem.exists(_settings.cacheDir))
			FileSystem.createDirectory(_settings.cacheDir);

		Font.fontPathCacheFile = Path.join([_settings.cacheDir, "fontcache.tsv"]);

		var content = File.getContent(_domDocumentPath);
		_domEl = new Access(Xml.parse(content).firstElement());
		_document = new XFLDocument(path);
		parseDocument(_document, _domEl);
		_document._finalize();
		if (_settings.dummyBitmaps) {
			_document.resolveBitmap = (bitmap:XFLBitmap) -> {
				return bitmap.id;
			}
		} else {
			_document.resolveBitmap = (bitmap:XFLBitmap) -> {
				return getMediaData(bitmap);
			}
		}
		return _document;
		#else
		throw "File system not supported.";
		#end
	}

	function parseDocument(document:XFLDocument, el:Access) {
		document.width = el.has.width ? Std.parseInt(el.att.width) : 550;
		document.height = el.has.height ? Std.parseInt(el.att.height) : 400;
		document.frameRate = el.has.frameRate ? Std.parseFloat(el.att.frameRate) : 24;
		document.guid = el.has.fileGUID ? el.att.fileGUID : "";

		if (el.hasNode.media) {
			for (mediaEl in el.node.media.elements) {
				parseMedia(mediaEl);
			}
		}
		if (el.hasNode.fonts) {
			for (fontEl in el.node.fonts.elements) {
				parseFont(fontEl);
			}
		}
		var sceneMap:Map<Xml, XFLSymbol> = new Map();
		if (el.hasNode.timelines) {
			for (timelineEl in el.node.timelines.elements) {
				sceneMap.set(cast timelineEl, parseScene(timelineEl));
			}
		}
		var pendingTimelineMap:Map<XFLSymbol, Xml> = new Map();
		if (el.hasNode.symbols) {
			for (symbolEl in el.node.symbols.elements) {
				parseSymbol(symbolEl, pendingTimelineMap);
			}
		}

		for (timelineEl in sceneMap.keys()) {
			sceneMap.get(timelineEl).timeline = parseTimeline(cast timelineEl);
		}

		for (symbol in pendingTimelineMap.keys()) {
			var timelineEl = new Access(pendingTimelineMap.get(symbol));
			symbol.timeline = parseTimeline(timelineEl);
			var rootEl = new Access(timelineEl.x.parent.parent);
			if (rootEl.name == "DOMComponentItem") {
				symbol.isComponent = true;
				// var parametersXml = Xml.parse(rootEl.node.parametersAsXML.innerData);
				// for (param in parametersXml.elements()) {
				// 	var p = new Access(param);
				// 	var inspectable = p.node.Inspectable;
				// 	var name = inspectable.att.name;
				// 	var value = inspectable.att.defaultValue;
				// 	var type = inspectable.att.type;
				// 	trace(name, value, type);
				// }
			}
		}

		return document;
	}

	function parseMedia(el:Access):XFLMedia {
		var media:XFLMedia = null;
		switch (el.name) {
			case "DOMSoundItem":
				if (!_settings.ignoreSounds)
					media = parseSound(el);
			case "DOMBitmapItem":
				if (!_settings.ignoreBitmaps)
					media = parseBitmap(el);
			default:
				throw "Unknown media type: " + el.name;
		};
		return media;
	}

	function parseSound(el:Access):XFLSound {
		var sound = new XFLSound();
		sound.id = _soundId++;
		sound.href = el.att.href; // el.att.sourceExternalFilepath
		sound.name = Utils.nameFromHref(sound.href);
		_itemPathMap.set(el.att.name, sound);
		_document.sounds.add(sound);
		var format = el.att.format;
		var split = format.toLowerCase().split(" ");
		sound.sampleCount = Std.parseInt(el.att.sampleCount);
		sound.sampleRate = Std.parseInt(split[0]) * 1000;
		sound.bitsPerSample = Std.parseInt(split[1]);
		sound.channelCount = split[2] == "stereo" ? 2 : 1;
		sound.dataLength = el.has.dataLength ? Std.parseInt(el.att.dataLength) : 0;
		sound.isMP3 = el.has.cacheFormat; // appears to only be an attribute for MP3s
		sound.binDataHref = el.att.soundDataHRef;
		return sound;
	}

	function parseBitmap(el:Access):XFLBitmap {
		var bitmap = new XFLBitmap();
		bitmap.id = _bitmapId++;
		bitmap.href = Utils.fixHref(el.att.href); // el.att.sourceExternalFilepath
		bitmap.name = Utils.nameFromHref(bitmap.href);
		_itemPathMap.set(el.att.name, bitmap);
		_document.bitmaps.add(bitmap);
		bitmap.width = Math.round(Std.parseInt(el.att.frameRight) / 20);
		bitmap.height = Math.round(Std.parseInt(el.att.frameBottom) / 20);
		bitmap.binDataHref = el.att.bitmapDataHRef;
		bitmap.allowSmoothing = el.has.allowSmoothing && el.att.allowSmoothing == "true";
		return bitmap;
	}

	function parseFont(el:Access):XFLFont {
		var font = new XFLFont();
		font.id = _fontId++;
		font.href = Utils.fixHref(el.att.name);
		font.name = Utils.nameFromHref(font.href);
		_itemPathMap.set(el.att.name, font);
		_document.fonts.add(font);
		return font;
	}

	function parseSymbol(el:Access, pendingTimelineMap:Map<XFLSymbol, Xml>):XFLSymbol {
		var symbol = new XFLSymbol();
		symbol.id = _symbolId++;
		symbol.href = Utils.fixHref(el.att.href);
		symbol.name = Utils.nameFromHref(symbol.href);
		_document.symbols.add(symbol);

		#if sys
		var path = Path.join([_dir, "LIBRARY", symbol.href]);
		var content = File.getContent(path);
		var root = new Access(Xml.parse(content).firstElement());
		if (root.has.scaleGridLeft) {
			var left = Std.parseFloat(root.att.scaleGridLeft);
			var top = Std.parseFloat(root.att.scaleGridTop);
			var right = Std.parseFloat(root.att.scaleGridRight);
			var bottom = Std.parseFloat(root.att.scaleGridBottom);
			symbol.scale9Grid = new XFLRectangle(left, top, right - left, bottom - top);
		}
		if (root.has.linkageIdentifier) {
			symbol.linkageClassName = root.att.linkageIdentifier;
			if (root.has.linkageClassName)
				symbol.linkageBaseClassName = root.att.linkageClassName;
		} else if (root.has.linkageClassName) {
			symbol.linkageClassName = root.att.linkageClassName;
			if (root.has.linkageBaseClass)
				symbol.linkageBaseClassName = root.att.linkageBaseClass;
		}
		_itemPathMap.set(root.att.name, symbol);
		pendingTimelineMap.set(symbol, root.node.timeline.x.firstElement());
		#end
		return symbol;
	}

	function parseScene(el:Access):XFLSymbol {
		var scene = new XFLSymbol();
		scene.isScene = true;
		scene.href = Utils.fixHref(el.att.name);
		scene.name = Utils.nameFromHref(scene.href);
		scene.id = _symbolId++;
		_document.symbols.add(scene);
		return scene;
	}

	function parseTimeline(el:Access):XFLTimeline {
		var timeline = new XFLTimeline();
		timeline.name = el.att.name;
		if (el.hasNode.layers) {
			timeline.layers = [];
			for (layerEl in el.node.layers.elements) {
				if (_settings.excludeHiddenLayers && layerEl.has.visible && layerEl.att.visible == "false")
					continue;
				if (layerEl.att.name == "__HIDDEN__")
					continue;
				if (layerEl.att.name == "__META__") {
					var meta = layerEl.node.frames.node.DOMFrame?.node.Actionscript?.node.script?.innerData;
					timeline.meta = ExpressionParser.parse(meta);
					continue;
				}
				var layer = parseLayer(timeline, layerEl);
				layer.index = timeline.layers.length;
				timeline.layers.push(layer);
				timeline.duration = Std.int(Math.max(timeline.duration, layer.duration));
			}
			timeline.layers.reverse();
		}
		return timeline;
	}

	function parseLayer(timeline:XFLTimeline, el:Access):XFLLayer {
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
			layer.frames = [];
			var prevFrame:XFLFrame = null;
			for (frameEl in el.node.frames.elements) {
				var frame = parseFrame(layer, frameEl);
				layer.frames.push(frame);
				layer.duration = Std.int(Math.max(layer.duration, frame.index + frame.duration));
			}
			for (i in 0...layer.frames.length) {
				var frame = layer.frames[i];
				var nextFrame = i + 1 < layer.frames.length ? layer.frames[i + 1] : null;
				if (_settings.convertShapeTweensToKeyFrames && frame.tween?.type == SHAPE) {
					var shapeTween:XFLShapeTween = cast frame.tween;
					convertShapeTweenToKeyFrames(layer, shapeTween, frame, nextFrame);
					frame.tween = null;
				} else if (_settings.convertClassicTweensToKeyFrames && frame.tween?.type == CLASSIC) {
					var classicTween:XFLClassicTween = cast frame.tween;
					convertClassicTweenToKeyFrames(layer, classicTween, frame, nextFrame);
					frame.tween = null;
				} else if (_settings.convertMotionTweensToKeyFrames && frame.tween?.type == MOTION) {
					var motionTween:XFLMotionTween = cast frame.tween;
					convertMotionTweenToKeyFrames(layer, motionTween, frame, nextFrame);
					frame.tween = null;
				}
				prevFrame = frame;
			}
		}
		return layer;
	}

	public function convertShapeTweenToKeyFrames(layer:XFLLayer, shapeTween:XFLShapeTween, frame:XFLFrame, nextFrame:XFLFrame) {
		var shapeA = frame.firstShape;
		var shapeB = nextFrame?.firstShape;
		for (f in (frame.index + 1)...(frame.index + frame.duration)) {
			var t = (f - frame.index) / (nextFrame.index - frame.index);
			var evaluatedXFLShape = shapeTween.evaluate(shapeA, shapeB, t);
			var newFrame = new XFLFrame();
			newFrame.index = f;
			newFrame.elements = [evaluatedXFLShape];
			layer.frames.push(newFrame);
		}
	}

	public function convertClassicTweenToKeyFrames(layer:XFLLayer, classicTween:XFLClassicTween, frame:XFLFrame, nextFrame:XFLFrame) {
		var instanceA = frame.firstSymbolInstance;
		var instanceB = nextFrame?.firstSymbolInstance;
		for (f in (frame.index + 1)...(frame.index + frame.duration)) {
			var t = (f - frame.index) / (nextFrame.index - frame.index);
			var evaluatedXFLSymbolInstance = classicTween.evaluate(instanceA, instanceB, t);
			var newFrame = new XFLFrame();
			newFrame.index = f;
			newFrame.elements = [evaluatedXFLSymbolInstance];
			layer.frames.push(newFrame);
		}
	}

	public function convertMotionTweenToKeyFrames(layer:XFLLayer, motionTween:XFLMotionTween, frame:XFLFrame, nextFrame:XFLFrame) {
		throw "Not implemented";
	}

	function parseFrame(layer:XFLLayer, el:Access):XFLFrame {
		var frame = new XFLFrame();
		if (el.has.index) {
			frame.index = Std.parseInt(el.att.index);
		}
		frame.duration = el.has.duration ? Std.parseInt(el.att.duration) : 1;
		if (el.has.name) {
			frame.name = el.att.name;
		}
		if (el.has.tweenType) {
			frame.tween = parseTween(el);
		}
		if (el.hasNode.Actionscript && el.node.Actionscript.hasNode.script) {
			var actionScript = el.node.Actionscript.node.script.innerData;
			frame.actions = parseActionScript(actionScript);
		}

		if (el.hasNode.elements) {
			frame.elements = [];
			for (element in el.node.elements.elements) {
				var element2 = parseElement(element);
				if (element2 != null)
					frame.elements.push(element2);
			}
		}
		return frame;
	}

	function parseActionScript(as:String):Array<XFLAction> {
		var lines = lineRegEx.split(as);
		var actions:Array<XFLAction> = [];
		for (line in lines) {
			if (stopRegEx.match(line)) {
				actions.push(STOP);
			} else if (visibleRegEx.match(line)) {
				actions.push(VISIBLE(visibleRegEx.matched(1) == "true"));
			}
		}
		return actions;
	}

	function parseTween(el:Access):XFLTween {
		var tween:XFLTween;
		switch (el.att.tweenType) {
			case "motion":
				var classicTween:XFLClassicTween = new XFLClassicTween();
				if (el.has.motionTweenRotate) {
					classicTween.rotation = switch (el.att.motionTweenRotate) {
						case "clockwise":
							CLOCKWISE;
						case "counter-clockwise":
							COUNTER_CLOCKWISE;
						case "auto":
							AUTO;
						default:
							NONE;
					};
					if (el.has.motionTweenRotateTimes) {
						classicTween.numRotations = Std.parseInt(el.att.motionTweenRotateTimes);
					}
				}
				tween = classicTween;

			case "motion object":
				var motionTween = new XFLMotionTween();
				tween = motionTween;
			case "shape":
				var shapeTween = new XFLShapeTween();
				if (el.hasNode.MorphShape) {
					for (morphSegmentEl in el.node.MorphShape.node.morphSegments.nodes.MorphSegment) {
						shapeTween.morphSegments.push(parseMorphSegment(morphSegmentEl));
					}
				}
				tween = shapeTween;
			default:
				throw "Unknown tween type: " + el.att.tweenType;
		}
		if (el.hasNode.tweens) {
			tween.easing = [];
			for (easeEl in el.node.tweens.elements) {
				if (easeEl.has.easeMethodName && easeEl.att.easeMethodName == "none")
					continue;
				var ease = new XFLEase();
				ease.target = switch (easeEl.att.target) {
					case "position":
						POSITION;
					case "scale":
						SCALE;
					case "rotation":
						ROTATION;
					case "colors":
						COLORS;
					case "filters":
						FILTERS;
					default:
						ALL;
				};
				switch (easeEl.name) {
					case "CustomEase":
						ease.type = CUSTOM;
						ease.points = [];
						for (pointEl in easeEl.nodes.Point) {
							ease.points.push(parsePoint(pointEl));
						}
					default:
						if (easeEl.has.method) {
							ease.type = switch (easeEl.att.method) {
								case "quadIn": QUAD_IN;
								case "quadOut": QUAD_OUT;
								case "quadInOut": QUAD_IN_OUT;
								case "cubicIn": CUBIC_IN;
								case "cubicOut": CUBIC_OUT;
								case "cubicInOut": CUBIC_IN_OUT;
								case "quartIn": QUART_IN;
								case "quartOut": QUART_OUT;
								case "quartInOut": QUART_IN_OUT;
								case "quintIn": QUINT_IN;
								case "quintOut": QUINT_OUT;
								case "quintInOut": QUINT_IN_OUT;
								case "sineIn": SINE_IN;
								case "sineOut": SINE_OUT;
								case "sineInOut": SINE_IN_OUT;
								case "backIn": BACK_IN;
								case "backOut": BACK_OUT;
								case "backInOut": BACK_IN_OUT;
								case "circIn": CIRC_IN;
								case "circOut": CIRC_OUT;
								case "circInOut": CIRC_IN_OUT;
								case "bounceIn": BOUNCE_IN;
								case "bounceOut": BOUNCE_OUT;
								case "bounceInOut": BOUNCE_IN_OUT;
								case "elasticIn": ELASTIC_IN;
								case "elasticOut": ELASTIC_OUT;
								case "elasticInOut": ELASTIC_IN_OUT;
								default: CLASSIC;
							};
						} else {
							ease.type = CLASSIC;
						}
						if (ease.type == CLASSIC)
							ease.classicEase = Std.parseFloat(easeEl.att.intensity);
				}
				tween.easing.push(ease);
			}
		} else if (el.has.acceleration) {
			tween.easing = [new XFLEase(ALL, CLASSIC, Std.parseFloat(el.att.acceleration))];
		}
		return tween;
	}

	function parseMorphSegment(el:Access):XFLMorphSegment {
		var morphSegment = new XFLMorphSegment();
		if (el.has.startPointA) {
			morphSegment.startPointA = parsePointString(el.att.startPointA);
		}
		if (el.has.startPointB) {
			morphSegment.startPointB = parsePointString(el.att.startPointB);
		}
		if (el.has.strokeIndex1) {
			morphSegment.strokeIndex1 = Std.parseInt(el.att.strokeIndex1);
		}
		if (el.has.strokeIndex2) {
			morphSegment.strokeIndex2 = Std.parseInt(el.att.strokeIndex2);
		}
		if (el.has.fillIndex1) {
			morphSegment.fillIndex1 = Std.parseInt(el.att.fillIndex1);
		}
		if (el.has.fillIndex2) {
			morphSegment.fillIndex2 = Std.parseInt(el.att.fillIndex2);
		}
		for (childEl in el.elements) {
			switch (childEl.name) {
				case "MorphCurves":
					morphSegment.curves.push(parseMorphCurve(childEl));
				default:
					throw "Unknown child element type: " + childEl.name;
			}
		}
		return morphSegment;
	}

	function parseMorphCurve(el:Access):XFLMorphCurve {
		var morphCurve = new XFLMorphCurve();
		if (el.has.controlPointA) {
			morphCurve.controlPointA = parsePointString(el.att.controlPointA);
		}
		if (el.has.controlPointB) {
			morphCurve.controlPointB = parsePointString(el.att.controlPointB);
		}
		if (el.has.anchorPointA) {
			morphCurve.anchorPointA = parsePointString(el.att.anchorPointA);
		}
		if (el.has.anchorPointB) {
			morphCurve.anchorPointB = parsePointString(el.att.anchorPointB);
		}
		if (el.has.isLine) {
			morphCurve.isLine = el.att.isLine == "true";
		}
		return morphCurve;
	}

	function parseElement(el:Access):XFLElement {
		var element:XFLElement = null;
		switch (el.name) {
			case "DOMShape":
				element = parseShape(el);
			case "DOMSymbolInstance", "DOMComponentInstance":
				element = parseSymbolInstance(el);
			case "DOMBitmapInstance":
				element = parseBitmapInstance(el);
			case "DOMGroup":
				element = parseGroup(el);
			case "DOMStaticText", "DOMDynamicText", "DOMInputText":
				var textField = parseTextField(el);
				element = textField;
				var convertToShape = (el.name == "DOMStaticText" && _settings.convertStaticTextToShapes || el.name != "DOMStaticText"
					&& _settings.convertDynamicTextToShapes);
				if (convertToShape) {
					if (textField.text != "" && !whiteSpaceRegEx.match(textField.text))
						element = Text2Shape.convert(textField);
					else
						element = null;
				}
			case "DOMOvalObject":
				element = parseOvalObject(el);
			case "DOMRectangleObject":
				element = parseRectangleObject(el);
			default:
				throw "Unknown element type: " + el.name;
		}
		return element;
	}

	function parseStrokeStyle(el:Access) {
		var strokeStyle = new XFLStrokeStyle();
		var strokeEl = new Access(el.x.firstElement());
		switch (strokeEl.name) {
			case "SolidStroke":
				strokeStyle.type = SOLID;
			case "DashedStroke":
				var length = strokeEl.has.dash1 ? Std.parseInt(strokeEl.att.dash1) : 3;
				var spacing = strokeEl.has.dash2 ? Std.parseInt(strokeEl.att.dash2) : 6;
				strokeStyle.type = DASHED(length, spacing);
			case "DottedStroke":
				var dotSpace = strokeEl.has.dotSpace ? Std.parseInt(strokeEl.att.dotSpace) : 3;
				strokeStyle.type = DOTTED(dotSpace);
			case "RaggedStroke":
				var pattern:XFLRaggedPattern = switch (strokeEl.has.pattern ? strokeEl.att.pattern : "") {
					case "solid": SOLID;
					case "simple": SIMPLE;
					case "random": RANDOM;
					case "dotted": DOTTED;
					case "random dotted": RANDOM_DOTTED;
					case "triple dotted": TRIPLE_DOTTED;
					case "random triple dotted": RANDOM_TRIPLE_DOTTED;
					default: SIMPLE;
				}
				var waveHeight:XFLRaggedWaveHeight = switch (strokeEl.has.waveHeight ? strokeEl.att.waveHeight : "") {
					case "flat": FLAT;
					case "wavy": WAVY;
					case "very wavy": VERY_WAVY;
					case "wild": WILD;
					default: WAVY;
				}
				var waveLength:XFLRaggedWaveLength = switch (strokeEl.has.waveLength ? strokeEl.att.waveLength : "") {
					case "very short": VERY_SHORT;
					case "short": SHORT;
					case "medium": MEDIUM;
					case "long": LONG;
					default: SHORT;
				}
				strokeStyle.type = RAGGED(pattern, waveHeight, waveLength);
			case "HatchedStroke":
				var thickness:XFLHatchedThickness = switch (strokeEl.has.thickness ? strokeEl.att.thickness : "") {
					case "hairline": HAIRLINE;
					case "thin": THIN;
					case "medium": MEDIUM;
					case "thick": THICK;
					default: HAIRLINE;
				}
				var space:XFLHatchedSpace = switch (strokeEl.has.space ? strokeEl.att.space : "") {
					case "very close": VERY_CLOSE;
					case "close": CLOSE;
					case "distant": DISTANT;
					case "very distant": VERY_DISTANT;
					default: DISTANT;
				}
				var jiggle:XFLHatchedJiggle = switch (strokeEl.has.jiggle ? strokeEl.att.jiggle : "") {
					case "none": NONE;
					case "bounce": BOUNCE;
					case "loose": LOOSE;
					case "wild": WILD;
					default: NONE;
				}
				var rotate:XFLHatchedRotate = switch (strokeEl.has.rotate ? strokeEl.att.rotate : "") {
					case "none": NONE;
					case "slight": SLIGHT;
					case "medium": MEDIUM;
					case "free": FREE;
					default: NONE;
				}
				var curve:XFLHatchedCurve = switch (strokeEl.has.curve ? strokeEl.att.curve : "") {
					case "straight": STRAIGHT;
					case "slight curve": SLIGHT_CURVE;
					case "medium curve": MEDIUM_CURVE;
					case "very curved": VERY_CURVED;
					default: STRAIGHT;
				}
				var length:XFLHatchedLength = switch (strokeEl.has.length ? strokeEl.att.length : "") {
					case "equal": EQUAL;
					case "slight variation": SLIGHT_VARIATION;
					case "medium variation": MEDIUM_VARIATION;
					case "random": RANDOM;
					default: EQUAL;
				}
				strokeStyle.type = HATCHED(thickness, space, jiggle, rotate, curve, length);
			case "StippleStroke":
				var dotSize:XFLStippleDotSize = switch (strokeEl.has.dotSize ? strokeEl.att.dotSize : "") {
					case "tiny": TINY;
					case "small": SMALL;
					case "medium": MEDIUM;
					case "large": LARGE;
					default: SMALL;
				}
				var variation:XFLStippleVariation = switch (strokeEl.has.variation ? strokeEl.att.variation : "") {
					case "one size": ONE_SIZE;
					case "small variation": SMALL_VARIATION;
					case "varied sizes": VARIED_SIZES;
					case "random sizes": RANDOM_SIZES;
					default: VARIED_SIZES;
				}
				var density:XFLStippleDensity = switch (strokeEl.has.density ? strokeEl.att.density : "") {
					case "very dense": VERY_DENSE;
					case "dense": DENSE;
					case "sparse": SPARSE;
					case "very sparse": VERY_SPARSE;
					default: SPARSE;
				}
				strokeStyle.type = STIPPLE(dotSize, variation, density);
			default:
				strokeStyle.type = SOLID;
		}
		if (strokeEl.has.scaleMode) {
			switch (strokeEl.att.scaleMode) {
				case "none":
					strokeStyle.scaleMode = NONE;
				case "normal":
					strokeStyle.scaleMode = NORMAL;
				case "horizontal":
					strokeStyle.scaleMode = HORIZONTAL;
				case "vertical":
					strokeStyle.scaleMode = VERTICAL;
			}
		}
		if (strokeEl.has.caps) {
			switch (strokeEl.att.caps) {
				case "none":
					strokeStyle.caps = NONE;
				case "round":
					strokeStyle.caps = ROUND;
				case "square":
					strokeStyle.caps = SQUARE;
			}
		}
		if (strokeEl.has.joints) {
			switch (strokeEl.att.joints) {
				case "miter":
					strokeStyle.joints = MITER;
				case "round":
					strokeStyle.joints = ROUND;
				case "bevel":
					strokeStyle.joints = BEVEL;
			}
		}
		if (strokeEl.has.weight) {
			strokeStyle.weight = Std.parseFloat(strokeEl.att.weight);
		}
		if (strokeEl.has.miterLimit && strokeStyle.joints == MITER) {
			strokeStyle.miterLimit = Std.parseFloat(strokeEl.att.miterLimit);
		}
		if (strokeEl.hasNode.VariablePointWidth) {
			strokeStyle.variablePointWidth = parseVariablePointWidth(strokeEl.node.VariablePointWidth);
		}
		if (strokeEl.hasNode.fill) {
			strokeStyle.fillStyle = parseFillStyle(strokeEl.node.fill);
		}
		return strokeStyle;
	}

	function parseVariablePointWidth(el:Access):XFLVariablePointWidth {
		var variablePointWidth = new XFLVariablePointWidth();
		for (markerEl in el.nodes.WidthMarker) {
			var left = markerEl.has.left ? Std.parseFloat(markerEl.att.left) : 0.5;
			var right = markerEl.has.right ? Std.parseFloat(markerEl.att.right) : 0.5;
			var position = markerEl.has.position ? Std.parseFloat(markerEl.att.position) : 0;
			var marker = new XFLVariablePointWidthMarker(position, left, right);
			variablePointWidth.markers.push(marker);
		}
		return variablePointWidth;
	}

	function parseFillStyle(el:Access) {
		var fillEl = new Access(el.x.firstElement());
		var fillStyle = new XFLFillStyle(parseFill(fillEl));
		return fillStyle;
	}

	function parseFill(el:Access) {
		var fill:XFLFill = switch (el.name) {
			case "SolidColor":
				parseSolidFill(el);
			case "RadialGradient", "LinearGradient":
				parseGradientFill(el);
			case "BitmapFill":
				parseBitmapFill(el);
			default:
				throw "Unknown fill type: " + el.name;
		};
		return fill;
	}

	function parseSolidFill(el:Access):XFLSolidFill {
		var fill = new XFLSolidFill();
		fill.color = el.has.color ? el.att.color : "#000000";
		fill.alpha = el.has.alpha ? Std.parseFloat(el.att.alpha) : 1.0;
		return fill;
	}

	function parseGradientFill(el:Access):XFLGradientFill {
		var fill = new XFLGradientFill();
		fill.gradientType = el.name == "LinearGradient" ? LINEAR : RADIAL;
		if (el.hasNode.matrix) {
			fill.matrix = parseMatrix(el.node.matrix.node.Matrix);
		}
		if (el.has.spreadMethod) {
			fill.spreadMethod = switch (el.att.spreadMethod) {
				case "pad": PAD;
				case "reflect": REFLECT;
				case "repeat": REPEAT;
				default: throw "Unknown spread method: " + el.att.spreadMethod;
			}
		}
		if (el.has.interpolationMethod) {
			fill.interpolationMethod = switch (el.att.interpolationMethod) {
				case "RGB": RGB;
				case "linearRGB": LINEAR_RGB;
				default: throw "Unknown interpolation method: " + el.att.interpolationMethod;
			}
		}
		for (entryEl in el.nodes.GradientEntry) {
			parseGradientEntry(entryEl, fill.colors, fill.alphas, fill.ratios);
		}
		return fill;
	}

	function parseGradientEntry(el:Access, colors:Array<String>, alphas:Array<Float>, ratios:Array<Float>) {
		colors.push(el.has.color ? el.att.color : "#000000");
		alphas.push(el.has.alpha ? Std.parseFloat(el.att.alpha) : 1.0);
		ratios.push(el.has.ratio ? Std.parseFloat(el.att.ratio) : 0.0);
	}

	function parseBitmapFill(el:Access):XFLBitmapFill {
		var fill = new XFLBitmapFill();
		if (el.hasNode.matrix) {
			fill.matrix = parseMatrix(el.node.matrix.node.Matrix);
			fill.matrix.a /= 20;
			fill.matrix.b /= 20;
			fill.matrix.c /= 20;
			fill.matrix.d /= 20;
		}
		fill.bitmapId = _itemPathMap.get(el.has.bitmapPath ? el.att.bitmapPath : "").id;
		return fill;
	}

	function _parseElementBase(element:XFLElement, el:Access) {
		if (el.hasNode.matrix && element.type != GROUP) {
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
				element.filters.push(parseFilter(filterEl));
			}
		}
	}

	function parseOvalObject(el:Access):XFLShape {
		var shape = new XFLShape();

		_parseElementBase(shape, el);

		convertPrimitiveStyles(shape, el);
		var fillStyle = shape.fillStyles.length > 0 ? 0 : -1;
		var strokeStyle = shape.strokeStyles.length > 0 ? 0 : -1;

		var w = Math.max(0, attrFloat(el, "objectWidth"));
		var h = Math.max(0, attrFloat(el, "objectHeight"));
		if (w <= 0 || h <= 0)
			return null;

		var rx = w * 0.5;
		var ry = h * 0.5;
		var cx = attrFloat(el, "x") + rx;
		var cy = attrFloat(el, "y") + ry;
		var innerRadius = Utils.clamp(attrFloat(el, "innerRadius"), 0, 99.999);
		var startAngle = attrFloat(el, "startAngle");
		var endAngle = attrFloat(el, "endAngle");
		var segments:Array<XFLSegment> = [];
		var fullRotation = Math.PI * 2;

		// Flash writes endAngle="0" for a complete oval, and omits it for the
		// same default. Equal start/end angles are also a complete oval.
		var isFull = !el.x.exists("endAngle") || endAngle == 0 || endAngle == startAngle;
		if (isFull) {
			appendEllipseArc(segments, cx, cy, rx, ry, 0, fullRotation);
			shape.edges.push(new XFLEdge(-1, fillStyle, strokeStyle, segments));

			if (innerRadius > 0) {
				var innerSegments:Array<XFLSegment> = [];
				appendEllipseArc(innerSegments, cx, cy, rx * innerRadius / 100, ry * innerRadius / 100, 0, -fullRotation);
				shape.edges.push(new XFLEdge(-1, fillStyle, strokeStyle, innerSegments));
				shape.winding = NON_ZERO;
			}
		} else {
			var sweepDegrees = endAngle - startAngle;
			if (sweepDegrees <= 0)
				sweepDegrees += 360;
			var start = startAngle * Math.PI / 180;
			var sweep = sweepDegrees * Math.PI / 180;
			var end = start + sweep;
			var outerStart = ellipsePoint(cx, cy, rx, ry, start);
			var outerEnd = ellipsePoint(cx, cy, rx, ry, end);
			appendEllipseArc(segments, cx, cy, rx, ry, start, sweep);

			if (innerRadius > 0) {
				var innerRx = rx * innerRadius / 100;
				var innerRy = ry * innerRadius / 100;
				var innerStart = ellipsePoint(cx, cy, innerRx, innerRy, start);
				var innerEnd = ellipsePoint(cx, cy, innerRx, innerRy, end);
				addLine(segments, outerEnd.x, outerEnd.y, innerEnd.x, innerEnd.y);
				appendEllipseArc(segments, cx, cy, innerRx, innerRy, end, -sweep);
				addLine(segments, innerStart.x, innerStart.y, outerStart.x, outerStart.y);
				shape.winding = NON_ZERO;
			} else {
				addLine(segments, outerEnd.x, outerEnd.y, cx, cy);
				addLine(segments, cx, cy, outerStart.x, outerStart.y);
			}

			shape.edges.push(new XFLEdge(-1, fillStyle, strokeStyle, segments));
		}

		return shape;
	}

	function parseRectangleObject(el:Access):XFLShape {
		var shape = new XFLShape();

		_parseElementBase(shape, el);

		convertPrimitiveStyles(shape, el);
		var fillStyle = shape.fillStyles.length > 0 ? 0 : -1;
		var strokeStyle = shape.strokeStyles.length > 0 ? 0 : -1;

		var x = attrFloat(el, "x");
		var y = attrFloat(el, "y");
		var w = Math.max(0, attrFloat(el, "objectWidth"));
		var h = Math.max(0, attrFloat(el, "objectHeight"));
		if (w <= 0 || h <= 0)
			return null;

		// Flash stores corner radii as percentages of half the shorter side.
		var maxRadius = Math.min(w, h) * 0.5;
		var tl = Utils.clamp(attrFloat(el, "topLeftRadius"), 0, maxRadius);
		var tr = Utils.clamp(attrFloat(el, "topRightRadius"), 0, maxRadius);
		var bl = Utils.clamp(attrFloat(el, "bottomLeftRadius"), 0, maxRadius);
		var br = Utils.clamp(attrFloat(el, "bottomRightRadius"), 0, maxRadius);

		var segments:Array<XFLSegment> = [];
		var startX = x + tl;
		var startY = y;
		addLine(segments, startX, startY, x + w - tr, y);
		addCorner(segments, x + w - tr, y, x + w, y, x + w, y + tr, tr);
		addLine(segments, x + w, y + tr, x + w, y + h - br);
		addCorner(segments, x + w, y + h - br, x + w, y + h, x + w - br, y + h, br);
		addLine(segments, x + w - br, y + h, x + bl, y + h);
		addCorner(segments, x + bl, y + h, x, y + h, x, y + h - bl, bl);
		addLine(segments, x, y + h - bl, x, y + tl);
		addCorner(segments, x, y + tl, x, y, startX, startY, tl);

		shape.edges.push(new XFLEdge(-1, fillStyle, strokeStyle, segments));

		return shape;
	}

	function parseShape(el:Access):XFLShape {
		var shape = new XFLShape();
		_parseElementBase(shape, el);
		if (el.has.isFloating) {
			shape.isFloating = el.att.isFloating == "true";
		}
		if (el.hasNode.fills) {
			shape.fillStyles = [];
			for (fillStyleEl in el.node.fills.elements) {
				shape.fillStyles[Std.parseInt(fillStyleEl.att.index) - 1] = parseFillStyle(fillStyleEl);
			}
		}
		if (el.hasNode.strokes) {
			shape.strokeStyles = [];
			for (strokeEl in el.node.strokes.elements) {
				shape.strokeStyles[Std.parseInt(strokeEl.att.index) - 1] = parseStrokeStyle(strokeEl);
			}
		}
		if (el.hasNode.edges) {
			shape.edges = [for (edgeEl in el.node.edges.elements) if (edgeEl.has.edges) parseEdge(edgeEl)];
		}

		return shape;
	}

	// -------- primitive shape conversion --------

	static inline function attrFloat(el:Access, name:String, defaultValue:Float = 0.0):Float {
		return el.x.exists(name) ? Std.parseFloat(el.x.get(name)) : defaultValue;
	}

	function convertPrimitiveStyles(shape:XFLShape, el:Access):Void {
		if (el.hasNode.fill && el.node.fill.x.firstElement() != null)
			shape.fillStyles.push(parseFillStyle(el.node.fill));
		if (el.hasNode.stroke && el.node.stroke.x.firstElement() != null)
			shape.strokeStyles.push(parseStrokeStyle(el.node.stroke));
	}

	static function appendEllipseArc(segments:Array<XFLSegment>, cx:Float, cy:Float, rx:Float, ry:Float, start:Float, sweep:Float):Void {
		var steps:Int = Math.ceil(Math.abs(sweep) / (Math.PI * 0.5) - 1e-9);
		if (steps < 1)
			steps = 1;
		var step = sweep / steps;
		var k = Math.tan(step * 0.5);
		for (i in 0...steps) {
			var a = start + i * step;
			var p0 = ellipsePoint(cx, cy, rx, ry, a);
			var p1 = ellipsePoint(cx, cy, rx, ry, a + step);
			var ca = snappedCos(a);
			var sa = snappedSin(a);
			var controlX = cx + rx * (ca - sa * k);
			var controlY = cy + ry * (sa + ca * k);
			addCurve(segments, p0.x, p0.y, controlX, controlY, p1.x, p1.y);
		}
	}

	static inline function ellipsePoint(cx:Float, cy:Float, rx:Float, ry:Float, angle:Float) {
		return {x: cx + rx * snappedCos(angle), y: cy + ry * snappedSin(angle)};
	}

	// Snap quarter-turns so closed loops use exactly identical vertices.
	static function snappedCos(angle:Float):Float {
		var normalized = Utils.positiveMod(angle, Math.PI * 2);
		var quarters = normalized / (Math.PI * 0.5);
		var nearest = Math.round(quarters);
		if (Math.abs(quarters - nearest) < 1e-9) {
			return switch (nearest % 4) {
				case 0: 1;
				case 1: 0;
				case 2: -1;
				default: 0;
			};
		}
		return Math.cos(angle);
	}

	static function snappedSin(angle:Float):Float {
		var normalized = Utils.positiveMod(angle, Math.PI * 2);
		var quarters = normalized / (Math.PI * 0.5);
		var nearest = Math.round(quarters);
		if (Math.abs(quarters - nearest) < 1e-9) {
			return switch (nearest % 4) {
				case 0: 0;
				case 1: 1;
				case 2: 0;
				default: -1;
			};
		}
		return Math.sin(angle);
	}

	static inline function addCorner(segments:Array<XFLSegment>, x0:Float, y0:Float, controlX:Float, controlY:Float, x1:Float, y1:Float, radius:Float):Void {
		if (radius > 0)
			addCurve(segments, x0, y0, controlX, controlY, x1, y1);
		else
			addLine(segments, x0, y0, x1, y1);
	}

	static function addLine(segments:Array<XFLSegment>, x0:Float, y0:Float, x1:Float, y1:Float):Void {
		if (x0 != x1 || y0 != y1)
			segments.push(LINE(x0, y0, x1, y1));
	}

	static function addCurve(segments:Array<XFLSegment>, x0:Float, y0:Float, controlX:Float, controlY:Float, x1:Float, y1:Float):Void {
		if (x0 == x1 && y0 == y1)
			return;
		segments.push(CURVE(x0, y0, controlX, controlY, x1, y1));
	}

	function parseEdge(el:Access):XFLEdge {
		var edge = new XFLEdge();

		for (c in new XFLEdgeIterator(el.att.edges)) {
			edge.segments.push(c);
		}
		if (el.has.fillStyle0) {
			edge.fillStyle0 = Std.parseInt(el.att.fillStyle0) - 1;
		}
		if (el.has.fillStyle1) {
			edge.fillStyle1 = Std.parseInt(el.att.fillStyle1) - 1;
		}
		if (el.has.strokeStyle) {
			edge.strokeStyle = Std.parseInt(el.att.strokeStyle) - 1;
		}
		return edge;
	}

	function parseSymbolInstance(el:Access):XFLSymbolInstance {
		var symbolInstance = new XFLSymbolInstance();
		_parseElementBase(symbolInstance, el);
		symbolInstance.symbolId = _itemPathMap.get(el.att.libraryItemName).id;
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
				var inspectable = p.node.Inspectable;
				var name = inspectable.att.name;
				var value = inspectable.att.defaultValue;
				var type = inspectable.att.type;
				symbolInstance.metaData.set(name, value);
			}
		}
		return symbolInstance;
	}

	function parseBitmapInstance(el:Access):XFLBitmapInstance {
		var bitmapInstance = new XFLBitmapInstance();
		_parseElementBase(bitmapInstance, el);
		bitmapInstance.bitmapId = _document.bitmaps.getByName(Utils.nameFromHref(el.att.libraryItemName)).id;
		return bitmapInstance;
	}

	function parseGroup(el:Access):XFLGroup {
		var group = new XFLGroup();
		_parseElementBase(group, el);
		for (element in el.node.members.elements) {
			group.elements.push(parseElement(element));
		}
		return group;
	}

	function parseTextField(el:Access):XFLTextField {
		var textField = new XFLTextField();
		_parseElementBase(textField, el);
		textField.selectable = el.has.isSelectable && el.att.isSelectable == "true";
		textField.width = el.has.width ? Std.parseFloat(el.att.width) : 0.0;
		textField.height = el.has.height ? Std.parseFloat(el.att.height) : 0.0;
		textField.password = false;
		textField.multiline = false;
		textField.wrap = true;

		if (textField.matrix == null)
			textField.matrix = new XFLMatrix();

		var m = textField.matrix;
		var left = el.has.left ? Std.parseFloat(el.att.left) : 0.0;
		var top = el.has.top ? Std.parseFloat(el.att.top) : 0.0;
		m.tx += m.a * left + m.c * top;
		m.ty += m.b * left + m.d * top;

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
				if (textAttrs.has.alignment) {
					textFormat.alignment = switch (textAttrs.att.alignment) {
						case "center":
							CENTER;
						case "right":
							RIGHT;
						default:
							LEFT;
					}
				}
				textFormat.letterSpacing = textAttrs.has.letterSpacing ? Std.parseFloat(textAttrs.att.letterSpacing) : null;
				textFormat.indent = textAttrs.has.indent ? Std.parseFloat(textAttrs.att.indent) : 0.0;
				textFormat.leftMargin = textAttrs.has.leftMargin ? Std.parseFloat(textAttrs.att.leftMargin) : 0.0;
				textFormat.rightMargin = textAttrs.has.rightMargin ? Std.parseFloat(textAttrs.att.rightMargin) : 0.0;
				textFormat.lineSpacing = textAttrs.has.lineSpacing ? Std.parseFloat(textAttrs.att.lineSpacing) : 0.0;
				textFormat.lineHeight = textAttrs.has.lineHeight ? Std.parseFloat(textAttrs.att.lineHeight) : 0.0;
				textFormat.font = textAttrs.has.face ? textAttrs.att.face : "ArialMT";
				textFormat.color = textAttrs.has.fillColor ? textAttrs.att.fillColor : "#000000";
				if (textAttrs.has.alpha) {
					textFormat.alpha = textAttrs.has.alpha ? Std.parseFloat(textAttrs.att.alpha) : 1.0;
				}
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

	function parseMatrix(el:Access):XFLMatrix {
		var matrix = new XFLMatrix();
		matrix.a = el.has.a ? Std.parseFloat(el.att.a) : 1.0;
		matrix.b = el.has.b ? Std.parseFloat(el.att.b) : 0.0;
		matrix.c = el.has.c ? Std.parseFloat(el.att.c) : 0.0;
		matrix.d = el.has.d ? Std.parseFloat(el.att.d) : 1.0;
		matrix.tx = el.has.tx ? Std.parseFloat(el.att.tx) : 0.0;
		matrix.ty = el.has.ty ? Std.parseFloat(el.att.ty) : 0.0;
		return matrix;
	}

	function parseColorTransform(el:Access):XFLColorTransform {
		var ct = new XFLColorTransform();
		if (el.has.tintMultiplier || el.has.tintColor) {
			var tintColor = el.has.tintColor ? el.att.tintColor : "#000000";
			var tintMultiplier = el.has.tintMultiplier ? Std.parseFloat(el.att.tintMultiplier) : 1.0;
			return XFLColorTransform.fromTint(tintColor, tintMultiplier);
		}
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

	function parseFilter(el:Access):XFLFilter {
		var type = switch el.name {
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
		var filter = new XFLFilter(type);
		for (key in el.x.attributes()) {
			var value:Dynamic = el.x.get(key);
			try {
				value = Json.parse(value);
			} catch (e) {}
			filter.params.set(key, value);
		}

		if (el.hasNode.GradientEntry) {
			var colors:Array<String> = [];
			var alphas:Array<Float> = [];
			var ratios:Array<Float> = [];
			for (entryEl in el.nodes.GradientEntry) {
				parseGradientEntry(entryEl, colors, alphas, ratios);
			}
			filter.params.set("colors", colors);
			filter.params.set("alphas", alphas);
			filter.params.set("ratios", ratios);
		}
		return filter;
	}

	function parsePoint(el:Access):XFLPoint {
		var point = new XFLPoint();
		point.x = el.has.x ? Std.parseFloat(el.att.x) : 0.0;
		point.y = el.has.y ? Std.parseFloat(el.att.y) : 0.0;
		return point;
	}

	function parsePointString(str:String):XFLPoint {
		var parts = str.split(",");
		if (parts.length != 2)
			throw "Invalid point string: " + str;
		var x = Utils.parseXFLTwips2(parts[0].trim());
		var y = Utils.parseXFLTwips2(parts[1].trim());
		Utils.assert(!Math.isNaN(x));
		Utils.assert(!Math.isNaN(y));
		return new XFLPoint(x, y);
	}

	public function recoverAllMedia() {
		#if sys
		if (_domEl == null) {
			throw "DOM not parsed.";
		}
		var medias:Array<XFLMedia> = (cast _document.bitmaps).concat(_document.sounds);
		for (media in medias) {
			var data = recoverMedia(media);
			if (data != null) {
				var path = Path.join([_document.libraryDirectory, media.href]);
				var dir = Path.directory(path);
				if (!FileSystem.exists(dir))
					FileSystem.createDirectory(dir);
				File.saveBytes(path, data);
			}
		}
		#else
		throw "File system not supported.";
		#end
	}

	public function getMediaData(media:XFLMedia):Bytes {
		#if sys
		var path = Path.join([_document.libraryDirectory, media.href]);
		if (FileSystem.exists(path))
			return File.getBytes(path);
		return recoverMedia(media);
		#end
		return null;
	}

	public function recoverMedia(media:XFLMedia):Bytes {
		#if sys
		var data:Bytes = null;
		var binDataPath = Path.join([_document.binDataDirectory, media.binDataHref]);
		var binDataExists = FileSystem.exists(binDataPath);
		if (binDataExists) {
			var binData = File.getBytes(binDataPath);
			trace('${media.href}: External file not found, recovering from binData: ' + binDataPath);
			var bytes = File.getBytes(binDataPath);
			switch (media.type) {
				case SOUND:
					var mime:String = null;
					var sound:XFLSound = cast media;
					var result = DatDecoder.decodeAudio(binData, sound.sampleRate, sound.bitsPerSample, sound.channelCount, sound.sampleCount,
						sound.dataLength);
					data = result.data;
				case BITMAP:
					var bitmap:XFLBitmap = cast media;
					if (Utils.isJPEG(bytes)) {
						data = bytes.sub(0, bytes.length - 16);
					} else {
						try {
							var binData = DatDecoder.decodeImage(bytes);
							data = PNGEncoder.encode(binData.data, binData.width, binData.height, binData.hasTransparency, 8);
						} catch (e) {
							trace("Error decoding image:", binDataPath, bitmap.href);
						}
					}
			}
		} else {
			trace('${media.href}: Bin data file "${binDataPath}" not found.');
		}
		return data;
		#else
		return null;
		#end
	}

	private static function getDefaultCacheDir():String {
		var base:String = null;
		#if sys
		switch (Sys.systemName()) {
			case "Windows":
				base = Sys.getEnv("LOCALAPPDATA");
			case "Mac":
				var h = Sys.getEnv("HOME");
				if (h != null)
					base = Path.join([h, "Library", "Caches"]);
			case "Linux":
				var h = Sys.getEnv("HOME");
				if (h != null)
					base = Path.join([h, ".cache"]);
		}
		if (base != null) {
			base = Path.join([base, "xfl-parser"]);
		} else {
			base = ".";
		}
		#end
		return base;
	}
}

private class ExpressionParser {
	// Static parser state
	static var src:String;
	static var i:Int;
	static var len:Int;

	public static function parse(source:String):Map<String, Dynamic> {
		src = source;
		i = 0;
		len = src.length;

		var result = new Map<String, Dynamic>();

		while (i < len) {
			skipSeparators();
			if (i >= len)
				break;

			// --- read name (stops at whitespace or '=') ---
			var nameStart = i;
			while (i < len) {
				var c = src.charCodeAt(i);
				if (isWs(c) || c == '='.code)
					break;
				i++;
			}
			var name = src.substring(nameStart, i);

			// --- expect '=' ---
			while (i < len && isWs(src.charCodeAt(i)))
				i++;
			if (i >= len || src.charCodeAt(i) != '='.code) {
				// malformed: skip to next statement terminator
				while (i < len && !isTerm(src.charCodeAt(i)))
					i++;
				continue;
			}
			i++; // consume '='

			while (i < len && isWs(src.charCodeAt(i)))
				i++;

			// --- parse value ---
			var value:Dynamic;
			if (i < len && src.charCodeAt(i) == '"'.code) {
				// quoted string, may contain escapes and embedded newlines
				i++;
				var buf = new StringBuf();
				while (i < len) {
					var c = src.charCodeAt(i);
					if (c == '\\'.code && i + 1 < len) {
						buf.add(switch (src.charAt(i + 1)) {
							case 'n': '\n';
							case 'r': '\r';
							case 't': '\t';
							case '"': '"';
							case '\\': '\\';
							case other: other;
						});
						i += 2;
					} else if (c == '"'.code) {
						i++;
						break;
					} else {
						buf.add(src.charAt(i));
						i++;
					}
				}
				value = buf.toString();
			} else {
				// bare token: ends at ';', newline, or end of input
				var start = i;
				while (i < len && !isTerm(src.charCodeAt(i)))
					i++;
				var raw = StringTools.trim(src.substring(start, i));
				value = switch (raw) {
					case "null": null;
					case "true": true;
					case "false": false;
					case _:
						var f = Std.parseFloat(raw);
						(Math.isNaN(f) && raw != "NaN") ? raw : f;
				}
			}

			if (name.length > 0)
				result.set(name, value);
		}
		return result;
	}

	// --- static helpers ---

	static inline function isWs(c:Int)
		return c == ' '.code || c == '\t'.code;

	static inline function isTerm(c:Int)
		return c == ';'.code || c == '\n'.code || c == '\r'.code;

	static function skipSeparators() {
		while (i < len) {
			var c = src.charCodeAt(i);
			if (isTerm(c) || isWs(c))
				i++;
			else
				break;
		}
	}
}
