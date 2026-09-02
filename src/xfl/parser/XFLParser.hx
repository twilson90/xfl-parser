package xfl.parser;

import haxe.Json;
import haxe.ds.StringMap;
import haxe.io.Path;
import haxe.xml.Access;
import xfl.core.*;
import xfl.core.Types;

using StringTools;

#if sys
import sys.io.File;
#end

class XFLParser {
	public var dir:String;
	public var domDocumentPath:String;
	public var publishSettingsPath:String;
	public var excludeHiddenLayers:Bool;

	public var document:Document;
	public var domEl:Access;

	public function new() {}

	public function parse(path:String):Document {
		#if sys
		dir = Path.directory(path);
		domDocumentPath = Path.join([dir, "DOMDocument.xml"]);
		publishSettingsPath = Path.join([dir, "PublishSettings.xml"]);

		var publishSettingsContent = File.getContent(publishSettingsPath);
		var publishSettingsEl = Xml.parse(publishSettingsContent);
		var el = new Access(publishSettingsEl.firstElement());
		for (profile in el.nodes.flash_profile) {
			if (profile.has.current && profile.att.current == "true") {
				var flash = profile.node.PublishFlashProperties;
				excludeHiddenLayers = flash.node.InvisibleLayer.innerData == "0";
				break;
			}
		}
		var content = File.getContent(domDocumentPath);
		var domEl = new Access(Xml.parse(content).firstElement());

		this.domEl = domEl;
		document = parseDocument(domEl);
		document.path = path;
		return document;
		#else
		throw "File system not supported.";
		#end
	}

	public function recoverMedia(saveDocument:Bool = false) {
		#if sys
		if (domEl == null) {
			throw "DOM not parsed.";
		}
		var changed = false;
		var mediaLookup = new StringMap<Access>();
		for (mediaEl in domEl.node.media.elements) {
			mediaLookup.set(mediaEl.att.name, mediaEl);
		}

		for (media in document.media) {
			var mediaEl = mediaLookup.get(media.name);
			// var oldHref = media.href;
			media.recover();
			// if (oldHref != media.href) {
			// 	mediaEl.att.sourceExternalFilepath = media.href;
			// 	changed = true;
			// }
		}

		// if (saveDocument && changed) {
		// 	File.copy(domDocumentPath, domDocumentPath + "_" + Std.string(Date.now().getTime()) + ".bak");
		// 	File.saveContent(domDocumentPath, domEl.x.toString());
		// }
		#else
		throw "File system not supported.";
		#end
	}

	function parseDocument(el:Access) {
		var document = new Document();
		document.width = Std.parseInt(el.att.width);
		document.height = Std.parseInt(el.att.height);
		document.frameRate = Std.parseFloat(el.att.frameRate);
		document.guid = el.has.fileGUID ? el.att.fileGUID : "";

		if (el.hasNode.media) {
			for (mediaEl in el.node.media.elements) {
				document.media.add(parseMedia(document, mediaEl));
			}
		}

		if (el.hasNode.fonts) {
			for (fontEl in el.node.fonts.elements) {
				document.fonts.add(parseFont(document, fontEl));
			}
		}

		if (el.hasNode.timelines) {
			for (timelineEl in el.node.timelines.elements) {
				document.timelines.add(parseTimeline(document, timelineEl));
			}
		}

		if (el.hasNode.symbols) {
			for (symbolEl in el.node.symbols.elements) {
				document.symbols.add(parseSymbol(document, symbolEl));
			}
		}
		return document;
	}

	function parseMedia(document:Document, el:Access):Media {
		var media:Media = switch (el.name) {
			case "DOMSoundItem":
				parseSound(document, el);
			case "DOMBitmapItem":
				parseBitmap(document, el);
			default:
				throw "Unknown media type: " + el.name;
		};
		if (media != null) {
			media.name = el.att.name;
			if (el.has.sourceExternalFilepath) {
				media.href = el.att.sourceExternalFilepath;
			} else if (el.has.href) {
				media.href = el.att.href;
			}
		}
		return media;
	}

	function parseSound(document:Document, el:Access):Sound {
		var sound = new Sound(document);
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

	function parseBitmap(document:Document, el:Access):Bitmap {
		var bitmap = new Bitmap(document);
		bitmap.width = Math.round(Std.parseInt(el.att.frameRight) / 20);
		bitmap.height = Math.round(Std.parseInt(el.att.frameBottom) / 20);
		bitmap.binDataHref = el.att.bitmapDataHRef;
		return bitmap;
	}

	function parseFont(document:Document, el:Access):Font {
		var font = new Font(document);
		font.name = el.att.name;
		return font;
	}

	function parseSymbol(document:Document, el:Access):Symbol {
		var symbol = new Symbol(document);
		// bizarre...
		var parts = el.att.href.split("/");
		for (i in 0...parts.length) {
			parts[i] = parts[i].trim();
		}
		symbol.href = parts.join("/");

		#if sys
		var path = Path.join([dir, "LIBRARY", symbol.href]);
		var content = File.getContent(path);
		var root = new Access(Xml.parse(content).firstElement());
		symbol.name = root.att.name;
		symbol.timeline = parseTimeline(symbol, new Access(root.node.timeline.x.firstElement()));
		if (el.has.scaleGridLeft) {
			var left = Std.parseFloat(el.att.scaleGridLeft);
			var top = Std.parseFloat(el.att.scaleGridTop);
			var right = Std.parseFloat(el.att.scaleGridRight);
			var bottom = Std.parseFloat(el.att.scaleGridBottom);
			symbol.scale9Grid = new Rectangle(left, top, right - left, bottom - top);
		}
		#end
		return symbol;
	}

	function parseTimeline(parent:Entity, el:Access):Timeline {
		var timeline = new Timeline(parent);
		timeline.name = el.att.name;
		if (el.hasNode.layers) {
			for (layerEl in el.node.layers.elements) {
				var layer = parseLayer(timeline, layerEl);
				layer.index = timeline.layers.length;
				timeline.layers.push(layer);
				timeline.duration = Std.int(Math.max(timeline.duration, layer.duration));
			}
			timeline.layers.reverse();
		}
		return timeline;
	}

	function parseLayer(timeline:Timeline, el:Access):Layer {
		var layer = new Layer(timeline);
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
			for (frameEl in el.node.frames.elements) {
				var frame = parseFrame(layer, frameEl);
				layer.frames.push(frame);
				layer.duration = Std.int(Math.max(layer.duration, frame.index + frame.duration));
			}
		}
		return layer;
	}

	function parseFrame(layer:Layer, el:Access):Frame {
		var frame = new Frame(layer);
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
			frame.tween = parseTween(el);
		}
		if (el.hasNode.Actionscript && el.node.Actionscript.hasNode.script) {
			frame.actionScript = el.node.Actionscript.node.script.innerData;
		}

		if (el.hasNode.elements) {
			for (element in el.node.elements.elements) {
				frame.elements.push(parseElement(frame, element));
			}
			// frame.elements.reverse(); // elements are serialized top to bottom
		}
		// mergeFloatingShapes(frame.elements);
		return frame;
	}

	// function mergeFloatingShapes(elements:Array<Element>) {
	// 	var i = 0;
	// 	var baseShape:Shape = null;
	// 	var len = elements.length;
	// 	while (i < len) {
	// 		var e = elements[i];
	// 		if (e._type == SHAPE) {
	// 			baseShape = cast e;
	// 			break;
	// 		}
	// 		i++;
	// 	}
	// 	if (baseShape == null)
	// 		return;
	// 	var j = i + 1;
	// 	while (j < len) {
	// 		var e = elements[j];
	// 		if (baseShape != null && e._type == SHAPE) {
	// 			baseShape.merge(cast e);
	// 			elements.splice(j, 1);
	// 			continue;
	// 		}
	// 		j++;
	// 	}
	// }

	function parseTween(el:Access):Tween {
		var tween:Tween;
		switch (el.att.tweenType) {
			case "motion":
				var classicTween:ClassicTween = new ClassicTween();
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
				var motionTween:MotionTween = new MotionTween();
				tween = motionTween;
			case "shape":
				var shapeTween:ShapeTween = new ShapeTween();
				if (el.hasNode.MorphShape) {
					for (morphSegmentEl in el.node.MorphShape.node.morphSegments.nodes.MorphSegment) {
						shapeTween.morphSegments.push(parseMorphSegment(morphSegmentEl));
					}
				}
				tween = shapeTween;

			default:
				throw "Unknown tween type: " + el.att.tweenType;
		};
		if (el.hasNode.tweens) {
			for (easeEl in el.node.tweens.elements) {
				if (easeEl.has.easeMethodName && easeEl.att.easeMethodName == "none")
					continue;
				var ease = new Ease();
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
							ease.classicEase = Std.parseInt(easeEl.att.intensity);
				}
				tween.easing.push(ease);
			}
		}
		return tween;
	}

	function parseMorphSegment(el:Access):ShapeTween.MorphSegment {
		var morphSegment = new ShapeTween.MorphSegment();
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

	function parseMorphCurve(el:Access):ShapeTween.MorphCurve {
		var morphCurve = new ShapeTween.MorphCurve();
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

	function parseElement(parent:Entity, el:Access):Element {
		var element:Element = switch (el.name) {
			case "DOMShape":
				parseShape(parent, el);
			case "DOMSymbolInstance", "DOMComponentInstance", "DOMBitmapInstance":
				parseInstance(parent, el);
			case "DOMGroup":
				parseGroup(parent, el);
			case "DOMStaticText", "DOMDynamicText", "DOMInputText":
				parseTextField(parent, el);
			default:
				throw "Unknown element type: " + el.name;
		}
		if (el.hasNode.matrix && element._type != GROUP) {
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
		return element;
	}

	function parseStrokeStyle(el:Access) {
		var strokeStyle = new StrokeStyle();
		var strokeEl = new Access(el.x.firstElement());
		switch (strokeEl.name) {
			case "SolidStroke":
				strokeStyle.type = SOLID;
			case "DashedStroke":
				strokeStyle.type = DASHED;
			case "HatchedStroke":
				strokeStyle.type = HATCHED;
			case "StippleStroke":
				strokeStyle.type = STIPPLE;
			case "RaggedStroke":
				strokeStyle.type = RAGGED;
			case "DottedStroke":
				strokeStyle.type = DOTTED;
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
		if (strokeEl.hasNode.fill) {
			strokeStyle.fillStyle = parseFillStyle(strokeEl.node.fill);
		}
		return strokeStyle;
	}

	function parseFillStyle(el:Access) {
		var fillEl = new Access(el.x.firstElement());
		var fillStyle = new FillStyle(parseFill(fillEl));
		return fillStyle;
	}

	function parseFill(el:Access) {
		var fill:Fill = switch (el.name) {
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

	function parseSolidFill(el:Access):SolidFill {
		var fill = new SolidFill();
		fill.color = el.has.color ? el.att.color : "#000000";
		fill.alpha = el.has.alpha ? Std.parseFloat(el.att.alpha) : 1.0;
		return fill;
	}

	function parseGradientFill(el:Access):GradientFill {
		var fill = new GradientFill();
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
			fill.entries.push(parseGradientEntry(entryEl));
		}
		return fill;
	}

	function parseBitmapFill(el:Access):BitmapFill {
		var fill = new BitmapFill();
		if (el.hasNode.matrix) {
			fill.matrix = parseMatrix(el.node.matrix.node.Matrix);
			fill.matrix.a /= 20;
			fill.matrix.b /= 20;
			fill.matrix.c /= 20;
			fill.matrix.d /= 20;
		}
		fill.bitmapPath = el.has.bitmapPath ? el.att.bitmapPath : "";
		return fill;
	}

	function parseGradientEntry(el:Access) {
		var entry = new GradientEntry();
		entry.color = el.has.color ? el.att.color : "#000000";
		entry.alpha = el.has.alpha ? Std.parseFloat(el.att.alpha) : 1.0;
		entry.ratio = el.has.ratio ? Std.parseFloat(el.att.ratio) : 0.0;
		return entry;
	}

	function parseShape(parent:Entity, el:Access):Shape {
		var shape = new Shape(parent);
		if (el.has.isFloating) {
			shape.isFloating = el.att.isFloating == "true";
		}
		if (el.hasNode.fills) {
			for (fillStyleEl in el.node.fills.elements) {
				shape.fillStyles[Std.parseInt(fillStyleEl.att.index) - 1] = parseFillStyle(fillStyleEl);
			}
		}
		if (el.hasNode.strokes) {
			for (strokeEl in el.node.strokes.elements) {
				shape.strokeStyles[Std.parseInt(strokeEl.att.index) - 1] = parseStrokeStyle(strokeEl);
			}
		}
		if (el.hasNode.edges) {
			shape.edges = [for (edgeEl in el.node.edges.elements) if (edgeEl.has.edges) parseEdge(edgeEl)];
		}
		return shape;
	}

	function parseEdge(el:Access):Edge {
		var edge = new Edge();
		for (c in new EdgeIterator(el.att.edges)) {
			edge.edges.push(c);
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

	function parseInstance(parent:Entity, el:Access):Instance {
		var instance:Instance = switch (el.name) {
			case "DOMSymbolInstance", "DOMComponentInstance":
				parseSymbolInstance(parent, el);
			case "DOMBitmapInstance":
				parseBitmapInstance(parent, el);
			default:
				throw "Unknown instance type: " + el.name;
		};
		instance.libraryItemName = el.att.libraryItemName;
		return instance;
	}

	function parseSymbolInstance(parent:Entity, el:Access):SymbolInstance {
		var symbolInstance = new SymbolInstance(parent);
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

	function parseBitmapInstance(parent:Entity, el:Access):BitmapInstance {
		var bitmapInstance = new BitmapInstance(parent);
		return bitmapInstance;
	}

	function parseGroup(parent:Entity, el:Access):Group {
		var group = new Group(parent);
		for (element in el.node.members.elements) {
			group.elements.push(parseElement(parent, element));
		}
		// mergeFloatingShapes(group.elements);
		return group;
	}

	function parseTextField(parent:Entity, el:Access):TextField {
		var textField = new TextField(parent);
		textField.selectable = el.has.isSelectable && el.att.isSelectable == "true";
		textField.width = el.has.width ? Std.parseFloat(el.att.width) : 0.0;
		textField.height = el.has.height ? Std.parseFloat(el.att.height) : 0.0;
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
		var textFormat:TextFormat;
		if (el.hasNode.textRuns) {
			for (textRun in el.node.textRuns.nodes.DOMTextRun) {
				var text = ~/\r/g.replace(textRun.node.characters.innerData, "\n");
				textFormat = new TextFormat();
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

	function parseMatrix(el:Access):Matrix {
		var matrix = new Matrix();
		matrix.a = el.has.a ? Std.parseFloat(el.att.a) : 1.0;
		matrix.b = el.has.b ? Std.parseFloat(el.att.b) : 0.0;
		matrix.c = el.has.c ? Std.parseFloat(el.att.c) : 0.0;
		matrix.d = el.has.d ? Std.parseFloat(el.att.d) : 1.0;
		matrix.tx = el.has.tx ? Std.parseFloat(el.att.tx) : 0.0;
		matrix.ty = el.has.ty ? Std.parseFloat(el.att.ty) : 0.0;
		return matrix;
	}

	function parseColorTransform(el:Access):ColorTransform {
		var ct = new ColorTransform();
		if (el.has.tintMultiplier || el.has.tintColor) {
			var tintColor = el.has.tintColor ? el.att.tintColor : "#000000";
			var tintMultiplier = el.has.tintMultiplier ? Std.parseFloat(el.att.tintMultiplier) : 1.0;
			return ColorTransform.fromTint(tintColor, tintMultiplier);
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

	function parseFilter(el:Access):Filter {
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
		var filter = new Filter(type);
		for (key in el.x.attributes()) {
			var value:Dynamic = el.x.get(key);
			try {
				value = Json.parse(value);
			} catch (e) {}
			filter.params.set(key, value);
		}

		if (el.hasNode.GradientEntry) {
			var entries:Array<GradientEntry> = [];
			for (entryEl in el.nodes.GradientEntry) {
				entries.push(parseGradientEntry(entryEl));
			}
			filter.params.set("entries", entries);
		}
		return filter;
	}

	function parsePoint(el:Access):Point {
		var point = new Point();
		point.x = el.has.x ? Std.parseFloat(el.att.x) : 0.0;
		point.y = el.has.y ? Std.parseFloat(el.att.y) : 0.0;
		return point;
	}

	function parsePointString(str:String):Point {
		var parts = str.split(",");
		if (parts.length != 2)
			throw "Invalid point string: " + str;
		var x = Utils.parseXflTwips2(parts[0].trim());
		var y = Utils.parseXflTwips2(parts[1].trim());
		Utils.assert(!Math.isNaN(x));
		Utils.assert(!Math.isNaN(y));
		return new Point(x, y);
	}
}
