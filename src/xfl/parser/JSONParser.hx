package xfl.parser;

import haxe.Json;
import haxe.ds.StringMap;
import haxe.io.Path;
import xfl.core.*;
import xfl.core.Types;
import haxe.zip.Reader;
import haxe.zip.Entry;
import haxe.io.BytesInput;
import haxe.io.Bytes;
#if sys
import sys.io.File;
#end

using Lambda;

@:access(xfl.core.Document)
class JSONParser {
	public function new() {}

	public function parse(filePath:String):Document {
		#if sys
		var bytes = File.getBytes(filePath);
		var document:Document = null;
		document = parseString(bytes.toString());
		document.path = filePath;
		return document;
		#else
		throw "File system not supported.";
		#end
	}

	public function parseString(json:String):Document {
		var o = Json.parse(json);
		var document = parseDocument(o);
		return document;
	}

	function parseDocument(o:Dynamic):Document {
		var document = new Document();
		document.guid = o.guid;
		document.frameRate = o.frameRate;
		document.width = o.width;
		document.height = o.height;
		document.media = parseCollection(o.media, (o) -> parseMedia(document, o));
		document.fonts = parseCollection(o.fonts, (o) -> parseFont(document, o));
		document.symbols = parseCollection(o.symbols, (o) -> parseSymbol(document, o));
		document.timelines = parseCollection(o.timelines, (o) -> parseTimeline(document, o));
		// document.finalize();
		return document;
	}

	function parseSymbol(document:Document, o:Dynamic):Symbol {
		var symbol = new Symbol(document);
		symbol.href = o.href;
		symbol.name = o.name;
		if (o.scale9Grid != null)
			symbol.scale9Grid = parseRectangle(o.scale9Grid);
		if (o.timeline != null)
			symbol.timeline = parseTimeline(symbol, o.timeline);
		return symbol;
	}

	function parseRectangle(o:Dynamic):Rectangle {
		return new Rectangle(o[0], o[1], o[2], o[3]);
	}

	function parsePoint(o:Dynamic):Point {
		return new Point(o[0], o[1]);
	}

	function parseMatrix(o:Dynamic):Matrix {
		return new Matrix(o[0], o[1], o[2], o[3], o[4], o[5]);
	}

	function parseColorTransform(o:Dynamic):ColorTransform {
		return new ColorTransform(o[0], o[1], o[2], o[3], o[4], o[5], o[6], o[7]);
	}

	function parseFilter(o:Dynamic):Filter {
		var type = Type.createEnumIndex(FilterType, o._type);
		var filter = new Filter(type);
		filter.params = Utils.objectToStringMap(o.params);
		return filter;
	}

	function parseFont(document:Document, o:Dynamic):Font {
		var font = new Font(document);
		font.name = o.name;
		return font;
	}

	function parseTimeline(parent:Entity, o:Dynamic):Timeline {
		var timeline = new Timeline(parent);
		timeline.duration = o.duration;
		timeline.name = o.name;
		timeline.layers = parseArray(o.layers, (o) -> parseLayer(timeline, o));
		return timeline;
	}

	function parseLayer(timeline:Timeline, o:Dynamic):Layer {
		var layer = new Layer(timeline);
		layer.duration = o.duration;
		layer.visible = o.visible;
		layer.name = o.name;
		layer.index = o.index;
		layer.layerType = Type.createEnumIndex(LayerType, o.layerType);
		layer.parentLayerIndex = o.parentLayerIndex;
		layer.frames = parseArray(o.frames, (o) -> parseFrame(layer, o));
		return layer;
	}

	function parseFrame(layer:Layer, o:Dynamic):Frame {
		var frame = new Frame(layer);
		frame.name = o.name;
		frame.index = o.index;
		frame.duration = o.duration;
		if (o.tween != null)
			frame.tween = parseTween(o.tween);
		if (o.actionScript != null)
			frame.actionScript = o.actionScript;
		frame.elements = parseArray(o.elements, (o) -> parseElement(frame, o));
		return frame;
	}

	function parseTween(o:Dynamic):Tween {
		var tween:Tween;
		var tweenType = Type.createEnumIndex(TweenType, o.tweenType);
		switch (tweenType) {
			case SHAPE:
				var shapeTween = new ShapeTween();
				shapeTween.morphSegments = parseArray(o.morphSegments, parseMorphSegment);
				tween = shapeTween;
			case MOTION:
				var motionTween = new MotionTween();
				tween = motionTween;
			case CLASSIC:
				var classicTween = new ClassicTween();
				classicTween.rotation = Type.createEnumIndex(TweenRotation, o.rotation);
				classicTween.numRotations = o.numRotations;
				tween = classicTween;
			default:
		}
		tween.easing = parseArray(o.easing, parseEase);
		return tween;
	}

	function parseMorphSegment(o:Dynamic):ShapeTween.MorphSegment {
		var morphSegment = new ShapeTween.MorphSegment();
		morphSegment.startPointA = parsePoint(o.startPointA);
		morphSegment.startPointB = parsePoint(o.startPointB);
		morphSegment.strokeIndex1 = o.strokeIndex1;
		morphSegment.strokeIndex2 = o.strokeIndex2;
		morphSegment.fillIndex1 = o.fillIndex1;
		morphSegment.fillIndex2 = o.fillIndex2;
		morphSegment.curves = parseArray(o.curves, parseMorphCurve);
		return morphSegment;
	}

	function parseMorphCurve(o:Dynamic):ShapeTween.MorphCurve {
		var morphCurve = new ShapeTween.MorphCurve();
		morphCurve.controlPointA = parsePoint(o.controlPointA);
		morphCurve.controlPointB = parsePoint(o.controlPointB);
		morphCurve.anchorPointA = parsePoint(o.anchorPointA);
		morphCurve.anchorPointB = parsePoint(o.anchorPointB);
		morphCurve.isLine = o.isLine;
		return morphCurve;
	}

	function parseEase(o:Dynamic):Ease {
		var ease = new Ease();
		ease.target = Type.createEnumIndex(EaseTarget, o.target);
		ease.points = parseArray(o.points, parsePoint);
		return ease;
	}

	function parseElement(parent:Entity, o:Dynamic):Element {
		var type = Type.createEnumIndex(ElementType, o._type);
		var element:Element;
		switch (type) {
			case SHAPE:
				var shape = new Shape(parent);
				shape.fillStyles = parseArray(o.fillStyles, parseFillStyle);
				shape.strokeStyles = parseArray(o.strokeStyles, parseStrokeStyle);
				shape.edges = parseArray(o.edges, parseEdge);
				element = shape;
			case SYMBOL_INSTANCE:
				var instance = new SymbolInstance(parent);
				instance.name = o.name;
				instance.symbolType = Type.createEnumIndex(SymbolType, o.symbolType);
				instance.firstFrame = o.firstFrame;
				instance.lastFrame = o.lastFrame;
				instance.loop = Type.createEnumIndex(SymbolLoop, o.loop);
				instance.visible = o.visible;
				instance.cacheAsBitmap = o.cacheAsBitmap;
				instance.exportAsBitmap = o.exportAsBitmap;
				instance.blendMode = Type.createEnumIndex(BlendMode, o.blendMode);
				instance.opaqueBackground = o.opaqueBackground;
				instance.libraryItemName = o.libraryItemName;
				element = instance;
			case BITMAP_INSTANCE:
				var instance = new BitmapInstance(parent);
				instance.libraryItemName = o.libraryItemName;
				element = instance;
			case GROUP:
				var group = new Group(parent);
				group.elements = parseArray(o.elements, (o) -> parseElement(group, o));
				element = group;
			case TEXT_FIELD:
				var textField = new TextField(parent);
				textField.selectable = o.selectable;
				textField.textFieldType = Type.createEnumIndex(TextFieldType, o.textFieldType);
				textField.width = o.width;
				textField.height = o.height;
				textField.wrap = o.wrap;
				textField.password = o.password;
				textField.multiline = o.multiline;
				textField.text = o.text;
				textField.textFormats = parseArray(o.textFormats, parseTextFormat);
				element = textField;
			default:
				throw "Unknown element type: " + o._type;
		}
		if (o.matrix != null)
			element.matrix = parseMatrix(o.matrix);
		if (o.origin != null)
			element.origin = parsePoint(o.origin);
		if (o.filters != null)
			element.filters = parseArray(o.filters, parseFilter);
		if (o.colorTransform != null)
			element.colorTransform = parseColorTransform(o.colorTransform);
		return element;
	}

	function parseTextFormat(o:Dynamic):TextFormat {
		var textFormat = new TextFormat();
		textFormat.size = o.size;
		textFormat.alignment = Type.createEnumIndex(TextAlignment, o.alignment);
		textFormat.indent = o.indent;
		textFormat.leftMargin = o.leftMargin;
		textFormat.rightMargin = o.rightMargin;
		textFormat.letterSpacing = o.letterSpacing;
		textFormat.lineSpacing = o.lineSpacing;
		textFormat.lineHeight = o.lineHeight;
		textFormat.font = o.font;
		textFormat.color = o.color;
		textFormat.kerning = o.kerning;
		textFormat.beginIndex = o.beginIndex;
		textFormat.endIndex = o.endIndex;
		return textFormat;
	}

	function parseEdge(o:Dynamic):Edge {
		var edge = new Edge();
		edge.fillStyle0 = o.fillStyle0;
		edge.fillStyle1 = o.fillStyle1;
		edge.strokeStyle = o.strokeStyle;
		var arities = Utils.getArities(Segment);
		edge.edges = Utils.decodeEnumArray(cast o.edges, Segment, arities);
		return edge;
	}

	function parseFillStyle(o:Dynamic):FillStyle {
		var fillStyle = new FillStyle(parseFill(o.fill));
		return fillStyle;
	}

	function parseFill(o:Dynamic):Fill {
		var type = Type.createEnumIndex(FillType, o._type);
		var fill:Fill;
		switch (type) {
			case SOLID:
				var solidFill = new SolidFill();
				solidFill.color = o.color;
				solidFill.alpha = o.alpha;
				fill = solidFill;
			case GRADIENT:
				var gradientFill = new GradientFill();
				gradientFill.gradientType = Type.createEnumIndex(GradientType, o.gradientType);
				if (o.matrix != null)
					gradientFill.matrix = parseMatrix(o.matrix);
				gradientFill.spreadMethod = Type.createEnumIndex(SpreadMethod, o.spreadMethod);
				gradientFill.interpolationMethod = Type.createEnumIndex(InterpolationMethod, o.interpolationMethod);
				gradientFill.entries = parseArray(o.entries, parseGradientEntry);
				fill = gradientFill;
			case BITMAP:
				var bitmapFill = new BitmapFill();
				if (o.matrix != null) {
					bitmapFill.matrix = parseMatrix(o.matrix);
				}
				bitmapFill.bitmapPath = o.bitmapPath;
				fill = bitmapFill;
			default:
				throw "Unknown fill type: " + o._type;
		};
		return fill;
	}

	function parseGradientEntry(o:Dynamic):GradientEntry {
		var entry = new GradientEntry();
		entry.color = o.color;
		entry.alpha = o.alpha;
		entry.ratio = o.ratio;
		return entry;
	}

	function parseStrokeStyle(o:Dynamic):StrokeStyle {
		var strokeStyle = new StrokeStyle();
		strokeStyle.type = Type.createEnumIndex(StrokeType, o.type);
		if (o.fillStyle != null) {
			strokeStyle.fillStyle = parseFillStyle(o.fillStyle);
		}
		strokeStyle.scaleMode = Type.createEnumIndex(LineScaleMode, o.scaleMode);
		strokeStyle.caps = Type.createEnumIndex(CapsStyle, o.caps);
		strokeStyle.joints = Type.createEnumIndex(JointsStyle, o.joints);
		strokeStyle.weight = o.weight;
		strokeStyle.miterLimit = o.miterLimit;
		return strokeStyle;
	}

	function parseMedia(document:Document, o:Dynamic):Media {
		var type = Type.createEnumIndex(MediaType, o._type);
		var media:Media;
		switch (type) {
			case SOUND:
				var sound = new Sound(document);
				sound.isMP3 = o.isMP3;
				sound.sampleCount = o.sampleCount;
				sound.sampleRate = o.sampleRate;
				sound.channelCount = o.channelCount;
				sound.bitsPerSample = o.bitsPerSample;
				sound.dataLength = o.dataLength;
				media = sound;
			case BITMAP:
				var bitmap = new Bitmap(document);
				bitmap.width = o.width;
				bitmap.height = o.height;
				media = bitmap;
			default:
				throw "Unknown media type: " + o._type;
		};
		media.name = o.name;
		media.href = o.href;
		return media;
	}

	function parseArray<T>(o:Dynamic, parser:Dynamic->T):Array<T> {
		var result:Array<T> = [];
		if (o != null) {
			var array:Array<Dynamic> = cast o;
			for (e in array) {
				result.push(parser(e));
			}
		}
		return result;
	}

	function parseCollection<T:Collection.NamedEntity>(o:Dynamic, parser:(Dynamic) -> T):Collection<T> {
		var result:Collection<T> = new Collection<T>();
		if (o != null) {
			var array:Array<Dynamic> = cast o;
			for (e in array) {
				result.add(parser(e));
			}
		}
		return result;
	}
}
