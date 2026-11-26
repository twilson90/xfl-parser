package xfl.factory;

import haxe.io.Bytes;
import haxe.zip.Compress;
import haxe.zip.Uncompress;
import lime.graphics.Image;
import openfl.display.Bitmap;
import openfl.display.BitmapData;
import openfl.display.BlendMode;
import openfl.display.CapsStyle;
import openfl.display.DisplayObject;
import openfl.display.FrameLabel;
import openfl.display.GradientType;
import openfl.display.Graphics;
import openfl.display.IBitmapDrawable;
import openfl.display.InterpolationMethod;
import openfl.display.JointStyle;
import openfl.display.LineScaleMode;
import openfl.display.MovieClip;
import openfl.display.Scene;
import openfl.display.Shape;
import openfl.display.SimpleButton;
import openfl.display.SpreadMethod;
import openfl.display.Sprite;
import openfl.display.Stage;
import openfl.display.Tilemap;
import openfl.display.Timeline;
import openfl.media.Video;
import openfl.display._internal.Context3DFill;
import openfl.display._internal.Context3DGraphics;
import openfl.display._internal.Context3DGraphicsBuffer;
import openfl.display._internal.DrawCommandBuffer;
import openfl.display._internal.IBitmapDrawableType;
import openfl.filters.BevelFilter;
import openfl.filters.BitmapFilter;
import openfl.filters.BlurFilter;
import openfl.filters.DropShadowFilter;
import openfl.filters.GlowFilter;
import openfl.geom.ColorTransform;
import openfl.geom.Matrix;
import openfl.geom.Point;
import openfl.geom.Rectangle;
import openfl.text.TextField;
import openfl.text.TextFormat;
import openfl.utils.ByteArray;
import openfl.utils._internal.FastHash;
import openfl.utils._internal.Float32Array;
import openfl.utils._internal.IndexArray;
import serializer.Serializer;
import xfl.XFLDocument;

using StringTools;

typedef OpenFlFactorySettings = {
	?frameRate:Float,
	?adjustFrameRate:Bool,
	?resolveBitmap:(XFLBitmap) -> Dynamic,
}

typedef CacheShapesOptions = {
	?lods:Array<Float>,
	?onProgress:(Int, Int, XFLShape) -> Void
}

typedef BundleOptions = {
	?compression:Int,
	?onProgress:(Int, Int) -> Void
}

typedef SymbolMeta = {
	var id:Int;
	var name:String;
	var ?baseClass:String;
	var ?packet:Int;
	var ?compressed:Bool;
}

typedef BitmapMeta = {
	var id:Int;
	var name:String;
	var width:Int;
	var height:Int;
}

@:access(openfl.utils._internal.IndexArray)
@:access(openfl.utils._internal.IIndexArray)
@:access(openfl.utils.ByteArrayData)
@:access(openfl.display._internal.Context3DGraphicsBuffer)
@:access(openfl.display.DisplayObject)
@:access(openfl.display.IBitmapDrawable)
@:access(openfl.display.Graphics)
@:access(openfl.display.BitmapData)
@:access(openfl.text.Font)
@:access(openfl.geom.Matrix)
@:access(openfl.geom.Rectangle)
@:access(openfl.geom.ColorTransform)
@:access(xfl.factory.IXFLElementDisplayObject)
@:access(xfl.XFLDocument)
class OpenFlFactory {
	public var symbolMetas:Map<Int, SymbolMeta> = null; // packed only
	public var bitmapMetas:Map<Int, BitmapMeta> = null; // packed only

	// -------------------------------------------------------------------
	// Source. Exactly one mode is active.
	// -------------------------------------------------------------------
	private var _document:XFLDocument; // live, or a fresh shell in packed mode
	private var _packets:Array<Bytes> = null; // packed only
	private var _symbolNameIndex:Map<String, Int> = null; // packed only
	private var _bitmapNameIndex:Map<String, Int> = null; // packed only

	// -------------------------------------------------------------------
	// Runtime
	// -------------------------------------------------------------------
	private var _serializerOptions:SerializerOptions;
	private var _bitmapCache:Map<XFLBitmap, BitmapData> = new Map();
	private var _bitmapIdLookup:Map<BitmapData, Int> = new Map();
	private var _caching:Bool = false;
	private var _settings:OpenFlFactorySettings;
	private var _frameRateExplicit:Bool = false;
	private var _beforeCreateHandlers:Map<XFLElementType, (XFLElement) -> DisplayObject> = new Map();
	private var _afterCreateHandlers:Map<IBitmapDrawableType, (DisplayObject) -> DisplayObject> = new Map();
	private var _metaHandlers:Map<String, (DisplayObject) -> DisplayObject> = new Map();

	static private var tempMatrix:Matrix = new Matrix();
	static private var tempColorTransform:ColorTransform = new ColorTransform();
	static private var tempRect:Rectangle = new Rectangle();
	static private var tempPoint:Point = new Point();
	static private var emptyFilterArray:Array<BitmapFilter> = [];
	static private var colorRegExPattern = ~/color/i;

	public function new(?document:XFLDocument, ?settings:OpenFlFactorySettings) {
		var packed = (document == null);
		this._document = packed ? new XFLDocument() : document;

		if (packed) {
			_packets = null;
			symbolMetas = new Map();
			bitmapMetas = new Map();
			_symbolNameIndex = new Map();
			_bitmapNameIndex = new Map();
		}

		var explicitFrameRate = settings?.frameRate;
		_frameRateExplicit = explicitFrameRate != null && explicitFrameRate > 0;

		_settings = settings = {
			frameRate: _frameRateExplicit
				? explicitFrameRate
				: (_document.frameRate > 0 ? _document.frameRate : 30),
			adjustFrameRate: settings?.adjustFrameRate ?? false,
			resolveBitmap: settings?.resolveBitmap,
		};

		if (packed) {
			_ensureSerializerOptions();
		}
		if (settings.resolveBitmap != null) {
			_document.resolveBitmap = settings.resolveBitmap;
		}
	}

	public static function fromBytes(bytes:Bytes, ?settings:OpenFlFactorySettings):OpenFlFactory {
		var factory = new OpenFlFactory(null, settings);
		factory._loadFromBytes(bytes);
		return factory;
	}

	private function _loadFromBytes(bytes:Bytes):Void {
		var magic = bytes.getString(0, 3);
		if (magic != "XFL")
			throw "Invalid XFL bytes";
		var s = new DeserializerImpl(bytes, 3, _serializerOptions);
		_document.frameRate = s.readValue();
		if (!_frameRateExplicit)
			_settings.frameRate = _document.frameRate > 0 ? _document.frameRate : 30;
		symbolMetas = s.readValue();
		bitmapMetas = s.readValue();
		_packets = s.readValue();
		for (meta in symbolMetas)
			_symbolNameIndex.set(meta.name, meta.id);
		for (meta in bitmapMetas)
			_bitmapNameIndex.set(meta.name, meta.id);
	}

	public function preloadAll():Void {
		if (_packets == null)
			return;
		for (id in symbolMetas.keys())
			getSymbolById(id);
		for (id in bitmapMetas.keys())
			getBitmapById(id);
	}

	// =========================================================================
	// BAKE
	// =========================================================================

	public function bake(?opts:BundleOptions):Bytes {
		#if !flash
		// Make sure every bitmap is resolved so _bitmapIdLookup is complete.
		for (bitmap in _getAllBitmaps())
			_getBitmapData(bitmap);

		_ensureSerializerOptions();

		var compression = opts?.compression;
		var onProgress = opts?.onProgress;

		var symbolMetas:Map<Int, SymbolMeta> = new Map();
		var bitmapMetas:Map<Int, BitmapMeta> = new Map();
		var packets:Array<Bytes> = [];

		var symbols = _getAllSymbols();
		var bitmaps = _getAllBitmaps();
		var total = symbols.length + bitmaps.length;
		var i = 0;
		var offset = 0;

		for (symbol in symbols) {
			var bytes = Serializer.serialize(symbol, _serializerOptions);
			var isCompressed = (compression == null || compression <= 0);
			var compressedBytes = isCompressed ? bytes : Compress.run(bytes, compression);
			symbolMetas.set(symbol.id, {
				id: symbol.id,
				name: symbol.name,
				baseClass: symbol.linkageBaseClassName,
				packet: offset++,
				compressed: isCompressed,
			});
			packets.push(compressedBytes);
			i++;
			if (onProgress != null)
				onProgress(i, total);
		}

		for (bitmap in bitmaps) {
			bitmapMetas.set(bitmap.id, {
				id: bitmap.id,
				name: bitmap.name,
				width: bitmap.width,
				height: bitmap.height,
			});
			i++;
			if (onProgress != null)
				onProgress(i, total);
		}

		var s = new SerializerImpl(_serializerOptions);
		s.raw.writeString("XFL");
		s.writeValue(_document.frameRate);
		s.writeValue(symbolMetas);
		s.writeValue(bitmapMetas);
		s.writeValue(packets);
		return s.serialize();
		#else
		return null;
		#end
	}

	// =========================================================================
	// SHAPE CACHING
	// =========================================================================

	public function cacheShapes(?opts:CacheShapesOptions) {
		var lods = opts?.lods ?? [1.0];
		var onProgress = opts?.onProgress;

		_caching = true;
		var i = 0;
		_getAllSymbols();
		var shapes = _document.getAllShapes();
		var total = shapes.length;
		for (xflShape in shapes) {
			var shape:Shape = cast _createDisplayObjectFromXFLElement(xflShape);
			xflShape.buffer = new ShapeBuffer(shape.graphics, lods);
			i++;
			if (onProgress != null)
				onProgress(i, total, xflShape);
		}
		_caching = false;
	}

	// =========================================================================
	// SOURCE ACCESSORS — dispatch on live vs packed
	// =========================================================================

	public function getSymbolById(id:Int):XFLSymbol {
		if (_packets == null)
			return _document.getSymbolById(id);
		var cached = _document.symbols.getById(id);
		if (cached != null)
			return cached;
		var meta = symbolMetas.get(id);
		if (meta == null)
			return null;
		_ensureSerializerOptions();
		var packetBytes = _packets[meta.packet];
		var bytes = meta.compressed ? packetBytes : Uncompress.run(packetBytes);
		var symbol:XFLSymbol = Serializer.deserialize(bytes, _serializerOptions);
		_document.symbols.add(symbol);
		_document._finalizeSymbol(symbol);
		return symbol;
	}

	public function getSymbolByName(name:String):XFLSymbol {
		if (_packets == null)
			return _document.getSymbolByName(name);
		var id = _symbolNameIndex.get(name);
		return id != null ? getSymbolById(id) : null;
	}

	public function getBitmapById(id:Int):XFLBitmap {
		if (_packets == null)
			return _document.getBitmapById(id);
		var cached = _document.bitmaps.getById(id);
		if (cached != null)
			return cached;
		var meta = bitmapMetas.get(id);
		if (meta == null)
			return null;
		var bitmap = new XFLBitmap();
		bitmap.id = id;
		bitmap.name = meta.name;
		bitmap.width = meta.width;
		bitmap.height = meta.height;
		_document.bitmaps.add(bitmap);
		_document._finalizeBitmap(bitmap);
		return bitmap;
	}

	public function getBitmapByName(name:String):XFLBitmap {
		if (_packets == null)
			return _document.getBitmapByName(name);
		var id = _bitmapNameIndex.get(name);
		return id != null ? getBitmapById(id) : null;
	}

	private function _getAllSymbols():Array<XFLSymbol> {
		if (_packets == null)
			return [for (s in _document.symbols) s];
		return [for (id in symbolMetas.keys()) getSymbolById(id)];
	}

	private function _getAllBitmaps():Array<XFLBitmap> {
		if (_packets == null)
			return [for (b in _document.bitmaps) b];
		return [for (id in bitmapMetas.keys()) getBitmapById(id)];
	}

	// =========================================================================
	// Public creators
	// =========================================================================

	public function createButton(name:String):SimpleButton2 {
		var xflSymbol = getSymbolByName(name);
		var upState:DisplayObject = null;
		var overState:DisplayObject = null;
		var downState:DisplayObject = null;
		var hitTestState:DisplayObject = null;
		for (i in 0...xflSymbol.timeline.duration) {
			var frameSprite = new Sprite();
			var elements = xflSymbol.timeline.getElements(i);
			for (element in elements) {
				frameSprite.addChild(_createDisplayObjectFromXFLElement(element));
			}
			switch (i) {
				case 0:
					upState = frameSprite;
				case 1:
					overState = frameSprite;
				case 2:
					downState = frameSprite;
				case 3:
					hitTestState = frameSprite;
				default:
			}
		}
		var button = new SimpleButton2(upState, overState, downState, hitTestState);
		@:privateAccess button.__xflDefinition = xflSymbol;
		return button;
	}

	private function _createFrameLabels(xflTimeline:XFLTimeline):Array<FrameLabel> {
		var labels:Array<FrameLabel> = [];
		for (layer in xflTimeline.layers) {
			for (frame in layer.frames) {
				if (frame.name != null)
					labels.push(new FrameLabel(frame.name, frame.index1));
			}
		}
		labels.sort((a, b) -> a.frame - b.frame);
		return labels;
	}

	private function _createMovieClipTimeline(xflTimeline:XFLTimeline):Timeline {
		var timeline = new XFLMovieClipTimeline();
		if (_settings.frameRate > 0)
			timeline.frameRate = _settings.frameRate;
		timeline.scenes = [new Scene("", _createFrameLabels(xflTimeline), xflTimeline.duration)];
		return timeline;
	}

	public function createMovieClip(name:String):MovieClip2 {
		var xflSymbol = getSymbolByName(name);
		var movieClip = new MovieClip2();
		@:privateAccess movieClip.__xflDefinition = xflSymbol;
		if (xflSymbol.timeline.meta != null) {
			for (key => value in xflSymbol.timeline.meta) {
				switch (key) {
					case "__shader":
						var shaderCls = Type.resolveClass(value);
						if (shaderCls == null)
							trace('Shader not found: ' + value);
						else
							movieClip.shader = Type.createInstance(shaderCls, []);
					default:
						var handler = _metaHandlers.get(key);
						if (handler != null)
							handler(movieClip);
				}
			}
		}
		movieClip.attachTimeline(_createMovieClipTimeline(xflSymbol.timeline));
		movieClip.__xflTimeline = new XFLTimelineSampler(this, xflSymbol.timeline, movieClip);
		movieClip.sample(1);
		return movieClip;
	}

	public function createSprite(name:String):Sprite2 {
		var sprite = new Sprite2();
		var xflSymbol = getSymbolByName(name);
		@:privateAccess sprite.__xflDefinition = xflSymbol;
		sprite.__xflTimeline = new XFLTimelineSampler(this, xflSymbol.timeline, sprite);
		sprite.__xflTimeline.sample(1);
		return sprite;
	}

	public function createGraphic(name:String, firstFrame:Int = 0, lastFrame:Int = -1, loop:XFLSymbolLoop = LOOP):MovieClip2 {
		var movieClip = createMovieClip(name);
		if (loop == SINGLE_FRAME)
			lastFrame = firstFrame;
		movieClip.__xflTimeline.startFrame = firstFrame;
		movieClip.__xflTimeline.endFrame = lastFrame;
		movieClip.__xflTimeline.loopMode = switch (loop) {
			case LOOP: LOOP;
			case LOOP_REVERSE: LOOP_REVERSE;
			case PLAY_ONCE: PLAY_ONCE;
			case PLAY_ONCE_REVERSE: PLAY_ONCE_REVERSE;
			default: LOOP;
		};
		movieClip.gotoAndStop(firstFrame);
		return movieClip;
	}

	public function createBitmap(name:String):Bitmap {
		var xflBitmap = getBitmapByName(name);
		var bitmap = new Bitmap2(_getBitmapData(xflBitmap));
		@:privateAccess bitmap.__xflDefinition = xflBitmap;
		return bitmap;
	}

	public function addBeforeCreateHandler<T:XFLElement>(type:XFLElementType, handler:T->DisplayObject):Void {
		_beforeCreateHandlers.set(type, cast handler);
	}

	public function addAfterCreateHandler<T:DisplayObject>(type:IBitmapDrawableType, handler:T->DisplayObject):Void {
		_afterCreateHandlers.set(type, cast handler);
	}

	public function addMetaHandler<T:DisplayObject>(key:String, handler:T->DisplayObject):Void {
		_metaHandlers.set(key, cast handler);
	}

	// =========================================================================
	// Element construction
	// =========================================================================

	private function _createDisplayObjectFromXFLElement(element:XFLElement):DisplayObject {
		var curr:DisplayObject = null;
		var handler1 = _beforeCreateHandlers.get(element.type);
		if (handler1 != null)
			curr = handler1(element);
		if (curr == null) {
			switch (element.type) {
				case SYMBOL:
					var xflSymbolInstance:XFLSymbolInstance = cast element;
					var xflSymbol = getSymbolById(xflSymbolInstance.symbolId);
					switch (xflSymbolInstance.symbolType) {
						case MOVIE_CLIP:
							curr = createMovieClip(xflSymbol.name);
						case GRAPHIC:
							curr = createGraphic(xflSymbol.name, xflSymbolInstance.firstFrame, xflSymbolInstance.lastFrame, xflSymbolInstance.loop);
						case BUTTON:
							curr = createButton(xflSymbol.name);
					}
					if (xflSymbol.scale9Grid != null)
						curr.scale9Grid = _xflRectToOpenFlRect(xflSymbol.scale9Grid, tempRect);
					if (xflSymbolInstance.exportAsBitmap) {
						if (element.bitmap == null)
							element.bitmap = _exportAsBitmap(curr);
						var eb:ExportBitmap = element.bitmap;
						var spr = new Sprite2();
						var bitmap = new Bitmap(eb.bitmap);
						bitmap.x = eb.x;
						bitmap.y = eb.y;
						spr.addChild(bitmap);
						curr = spr;
					}
				case BITMAP:
					var xflBitmapInstance:XFLBitmapInstance = cast element;
					var xflBitmap = getBitmapById(xflBitmapInstance.bitmapId);
					var bitmap = new Bitmap2(_getBitmapData(xflBitmap));
					bitmap.smoothing = xflBitmap.allowSmoothing;
					curr = bitmap;
				case GROUP:
					var xflGroup:XFLGroup = cast element;
					var group = new Group();
					for (e in xflGroup.elements)
						group.addChild(_createDisplayObjectFromXFLElement(e));
					curr = group;
				case SHAPE:
					var xflShape:XFLShape = cast element;
					var shape = new Shape2();
					var g = shape.graphics;

					if (!_caching && xflShape.buffer != null) {
						var buffer:ShapeBuffer = xflShape.buffer;
						buffer.applyToGraphics(g);
					} else {
						if (xflShape.fillStyles != null) {
							#if !flash
							if (xflShape.winding == NON_ZERO)
								g.setWinding(NON_ZERO);
							#end
							for (i in 0...xflShape.fillStyles.length) {
								var fillStyle = xflShape.fillStyles[i];
								var fill = fillStyle.fill;
								switch (fill.type) {
									case SOLID:
										var solid:XFLSolidFill = cast fill;
										g.beginFill(Utils.hexStringToInt(solid.color), solid.alpha);
									case GRADIENT:
										var gradientFill:XFLGradientFill = cast fill;
										var gradientType:GradientType = switch (gradientFill.gradientType) {
											case RADIAL: RADIAL;
											default: LINEAR;
										};
										var spreadMethod:SpreadMethod = switch (gradientFill.spreadMethod) {
											case REFLECT: REFLECT;
											case REPEAT: REPEAT;
											default: PAD;
										};
										var interpolationMethod:InterpolationMethod = switch (gradientFill.interpolationMethod) {
											case LINEAR_RGB: LINEAR_RGB;
											default: RGB;
										};
										var matrix = _xflMatrixToOpenFlMatrix(gradientFill.matrix, tempMatrix);
										var colors = gradientFill.colors.map((c) -> Utils.hexStringToInt(c));
										var alphas = gradientFill.alphas;
										var ratios = gradientFill.ratios.map((r) -> Std.int(r * 255));
										g.beginGradientFill(gradientType, cast colors, alphas, ratios, matrix, spreadMethod, interpolationMethod);
									case BITMAP:
										var xflBitmapFill:XFLBitmapFill = cast fill;
										var xflBitmap = getBitmapById(xflBitmapFill.bitmapId);
										var bitmapData = _getBitmapData(xflBitmap);
										var matrix = _xflMatrixToOpenFlMatrix(xflBitmapFill.matrix, tempMatrix);
										g.beginBitmapFill(bitmapData, matrix, true, xflBitmap.allowSmoothing);
									default:
								}
								var contours = xflShape.graph.getFillContours(i);
								for (contour in contours)
									_drawContour(g, contour.segments);
								g.endFill();
							}
						}

						if (xflShape.strokeStyles != null) {
							for (i in 0...xflShape.strokeStyles.length) {
								var strokeStyle = xflShape.strokeStyles[i];
								var fillStyle = strokeStyle.fillStyle;
								var fill = fillStyle.fill;
								var scaleMode:LineScaleMode = switch (strokeStyle.scaleMode) {
									case NONE: NONE;
									case NORMAL: NORMAL;
									case HORIZONTAL: HORIZONTAL;
									case VERTICAL: VERTICAL;
								};
								var caps:CapsStyle = switch (strokeStyle.caps) {
									case NONE: NONE;
									case ROUND: ROUND;
									case SQUARE: SQUARE;
								};
								var joints:JointStyle = switch (strokeStyle.joints) {
									case MITER: MITER;
									case ROUND: ROUND;
									case BEVEL: BEVEL;
								};
								// var variablePointWidth:VariablePointWidth = null;
								// if (strokeStyle.variablePointWidth != null) {
								// 	variablePointWidth = new VariablePointWidth([
								// 		for (marker in strokeStyle.variablePointWidth.markers)
								// 			new VariablePointWidthMarker(marker.position, marker.left, marker.right)
								// 	]);
								// }

								g.moveTo(0, 0);
								switch (fill.type) {
									case SOLID:
										var solidFill:XFLSolidFill = cast fill;
										g.lineStyle(strokeStyle.weight, Utils.hexStringToInt(solidFill.color), solidFill.alpha, true, scaleMode, caps, joints,
											strokeStyle.miterLimit);
									case GRADIENT:
										var gradientFill:XFLGradientFill = cast fill;
										g.lineStyle(strokeStyle.weight, 0, 1, true, scaleMode, caps, joints, strokeStyle.miterLimit);
										var gradientType:GradientType = switch (gradientFill.gradientType) {
											case LINEAR: LINEAR;
											case RADIAL: RADIAL;
										};
										var spreadMethod:SpreadMethod = switch (gradientFill.spreadMethod) {
											case PAD: PAD;
											case REFLECT: REFLECT;
											case REPEAT: REPEAT;
										};
										var interpolationMethod:InterpolationMethod = switch (gradientFill.interpolationMethod) {
											case LINEAR_RGB: LINEAR_RGB;
											case RGB: RGB;
										};
										var colors = gradientFill.colors.map((c) -> Utils.hexStringToInt(c));
										var alphas = gradientFill.alphas;
										var ratios = gradientFill.ratios.map((r) -> Std.int(r * 255));
										var matrix = _xflMatrixToOpenFlMatrix(gradientFill.matrix, new Matrix());
										g.lineGradientStyle(gradientType, cast colors, alphas, ratios, matrix, spreadMethod, interpolationMethod);
									case BITMAP:
										var bitmapFill:XFLBitmapFill = cast fill;
										var bitmapData = _getBitmapData(getBitmapById(bitmapFill.bitmapId));
										var matrix = _xflMatrixToOpenFlMatrix(bitmapFill.matrix, new Matrix());
										g.lineStyle(strokeStyle.weight, 0, 1, true, scaleMode, caps, joints, strokeStyle.miterLimit);
										g.lineBitmapStyle(bitmapData, matrix, true, true);
									default:
								}
								for (edge in xflShape.edges) {
									if (edge.strokeStyle == i)
										_drawContour(g, edge.segments, strokeStyle);
								}
								g.lineStyle();
							}
						}
					}
					curr = shape;
				case TEXT_FIELD:
					var xflTextField:XFLTextField = cast element;
					var textField = new TextField2();
					var textFormat = null;
					textField.width = xflTextField.width;
					textField.height = xflTextField.height;
					textField.text = xflTextField.text;
					for (xflTextFormat in xflTextField.textFormats) {
						textFormat = new TextFormat();
						textFormat.font = xflTextFormat.font;
						textFormat.align = switch (xflTextFormat.alignment) {
							case LEFT: LEFT;
							case RIGHT: RIGHT;
							case CENTER: CENTER;
						};
						textFormat.kerning = xflTextFormat.kerning;
						textFormat.rightMargin = Std.int(xflTextFormat.rightMargin);
						textFormat.leftMargin = Std.int(xflTextFormat.leftMargin);
						textFormat.letterSpacing = xflTextFormat.letterSpacing;
						textFormat.color = Utils.hexStringToIntWithAlpha(xflTextFormat.color, xflTextFormat.alpha);
						textFormat.indent = Std.int(xflTextFormat.indent);
						textField.setTextFormat(textFormat, xflTextFormat.beginIndex, xflTextFormat.endIndex);
					}
					if (textFormat != null)
						textField.defaultTextFormat = textFormat;

					switch (xflTextField.textFieldType) {
						case STATIC: textField.selectable = false;
						case INPUT: textField.type = INPUT;
						case DYNAMIC:
					}
					curr = textField;
				default:
					trace("Unsupported element type: " + element);
					var displayObject = new DisplayObject2();
					curr = displayObject;
			}
			cast(curr, IXFLElementDisplayObject).__xflElement = element;
			var handler2 = _afterCreateHandlers.get(_getDrawableType(curr));
			if (handler2 != null)
				curr = handler2(curr) ?? curr;
		}
		if (curr != null)
			_applyElementAttributes(curr, element, !_hasTimelineActionVisibility(curr));
		return curr;
	}

	private function _getDrawableType(displayObject:IBitmapDrawable):IBitmapDrawableType {
		#if flash
		if (Std.isOfType(displayObject, BitmapData))
			return BITMAP_DATA;
		if (Std.isOfType(displayObject, Bitmap))
			return BITMAP;
		if (Std.isOfType(displayObject, Shape))
			return SHAPE;
		if (Std.isOfType(displayObject, Sprite))
			return SPRITE;
		if (Std.isOfType(displayObject, Stage))
			return STAGE;
		if (Std.isOfType(displayObject, SimpleButton))
			return SIMPLE_BUTTON;
		if (Std.isOfType(displayObject, TextField))
			return TEXT_FIELD;
		if (Std.isOfType(displayObject, Video))
			return VIDEO;
		if (Std.isOfType(displayObject, Tilemap))
			return TILEMAP;
		return DISPLAY_OBJECT;
		#else
		return displayObject.__drawableType;
		#end
	}

	private function _exportAsBitmap(displayObject:DisplayObject):ExportBitmap {
		var m = #if flash new Matrix() #else Matrix.__pool.get() #end;
		#if flash
		var r = displayObject.getBounds(displayObject);
		#else
		var r = Rectangle.__pool.get();
		displayObject.__getBounds(r, m);
		#end
		var bd = new BitmapData(Math.ceil(r.width), Math.ceil(r.height), true, 0);
		m.tx = -r.x;
		m.ty = -r.y;
		bd.draw(displayObject, m);
		var eb = new ExportBitmap(bd, r.x, r.y);
		#if !flash Matrix.__pool.release(m); #end
		#if !flash Rectangle.__pool.release(r); #end
		return eb;
	}

	private function _drawContour(graphics:Graphics, segments:Array<XFLSegment>, ?style:XFLStrokeStyle) {
		var position = OpenFlFactory.tempPoint;
		position.setTo(Math.NaN, Math.NaN);

		if (style != null)
			segments = StrokeStyleEvaluator.evaluate(segments, style.type, style.weight);

		for (e in segments) {
			switch (e) {
				case LINE(x0, y0, x1, y1):
					if (position.x != x0 || position.y != y0)
						graphics.moveTo(x0, y0);
					graphics.lineTo(x1, y1);
					position.setTo(x1, y1);
				case CURVE(x0, y0, x1, y1, x2, y2):
					if (position.x != x0 || position.y != y0)
						graphics.moveTo(x0, y0);
					graphics.curveTo(x1, y1, x2, y2);
					position.setTo(x2, y2);
			}
		}
	}

	private function _flattenSegmentsToPolylines(segments:Array<XFLSegment>):Array<Array<{x:Float, y:Float}>> {
		var polylines:Array<Array<{x:Float, y:Float}>> = [];
		var current:Array<{x:Float, y:Float}> = null;

		for (seg in segments) {
			switch (seg) {
				case LINE(x0, y0, x1, y1):
					if (current == null || current[current.length - 1].x != x0 || current[current.length - 1].y != y0) {
						current = [{x: x0, y: y0}];
						polylines.push(current);
					}
					current.push({x: x1, y: y1});

				case CURVE(x0, y0, cx, cy, x1, y1):
					if (current == null || current[current.length - 1].x != x0 || current[current.length - 1].y != y0) {
						current = [{x: x0, y: y0}];
						polylines.push(current);
					}
					// quadratic Bezier subdivision
					var N = 10;
					for (i in 1...N + 1) {
						var t = i / N;
						var mt = 1 - t;
						var px = mt * mt * x0 + 2 * mt * t * cx + t * t * x1;
						var py = mt * mt * y0 + 2 * mt * t * cy + t * t * y1;
						current.push({x: px, y: py});
					}
			}
		}
		return polylines;
	}

	private function _applyElementAttributes(curr:DisplayObject, element:XFLElement, applyVisibility:Bool = true) {
		_setTransform(curr, element.matrix);
		_setColorTransform(curr, element.colorTransform);
		_setFilters(curr, element.filters);

		if (Std.isOfType(element, XFLSymbolInstance)) {
			var instance:XFLSymbolInstance = cast element;
			if (instance.name != null)
				curr.name = instance.name;
			if (applyVisibility)
				curr.visible = instance.visible;
			curr.blendMode = switch (instance.blendMode) {
				case NORMAL: NORMAL;
				case LAYER: LAYER;
				case DARKEN: DARKEN;
				case MULTIPLY: MULTIPLY;
				case LIGHTEN: LIGHTEN;
				case SCREEN: SCREEN;
				case OVERLAY: OVERLAY;
				case HARDLIGHT: HARDLIGHT;
				case ADD: ADD;
				case SUBTRACT: SUBTRACT;
				case DIFFERENCE: DIFFERENCE;
				case INVERT: INVERT;
				case ALPHA: ALPHA;
				case ERASE: ERASE;
			}
			curr.cacheAsBitmap = instance.cacheAsBitmap;
			#if (openfl >= "9.5.0")
			if (instance.metaData != null)
				curr.metaData = _mapToObject(instance.metaData);
			#end
		}
	}

	private function _hasTimelineActionVisibility(displayObject:DisplayObject):Bool {
		if (!Std.isOfType(displayObject, IXFLTimelineDisplayObject))
			return false;
		var sampler = cast(displayObject, IXFLTimelineDisplayObject).xflTimeline;
		return sampler != null && sampler.visibleFromAction != null;
	}

	// =========================================================================
	// Bitmap resolution
	// =========================================================================

	public function getBitmapDataById(id:Int):BitmapData {
		var bitmap = getBitmapById(id);
		return bitmap != null ? _getBitmapData(bitmap) : null;
	}

	private function _getBitmapData(bitmap:XFLBitmap):BitmapData {
		if (_bitmapCache.exists(bitmap))
			return _bitmapCache.get(bitmap);

		var data:Dynamic = (_document.resolveBitmap != null) ? _document.resolveBitmap(bitmap) : null;
		var bitmapData:BitmapData = null;

		if (Std.isOfType(data, BitmapData)) {
			bitmapData = cast data;
		} else if (Std.isOfType(data, Bytes)) {
			bitmapData = BitmapData.fromBytes(ByteArray.fromBytes(cast data));
		} else if (Std.isOfType(data, Int)) {
			bitmapData = _getDummyBitmapData(bitmap);
			_bitmapIdLookup.set(bitmapData, cast data);
		}

		if (bitmapData == null)
			bitmapData = _getDummyBitmapData(bitmap);

		_bitmapCache.set(bitmap, bitmapData);
		return bitmapData;
	}

	private static function _getDummyBitmapData(bitmap:XFLBitmap):BitmapData {
		var bitmapData = new BitmapData(1, 1, true, 0xffff00ff);
		#if !flash
		bitmapData.__resize(bitmap.width, bitmap.height);
		#end
		return bitmapData;
	}

	// =========================================================================
	// Serializer
	// =========================================================================

	private function _ensureSerializerOptions():Void {
		#if !flash
		if (_serializerOptions != null)
			return;

		var opts = new SerializerOptions();

		opts.addHandler(BitmapData, {
			serialize: (value:BitmapData, s:SerializerImpl) -> {
				if (value == null) {
					s.writeValue(0);
					return;
				}
				var id = _bitmapIdLookup.exists(value) ? _bitmapIdLookup.get(value) : -1;
				if (id != -1) {
					s.writeValue(1);
					s.writeValue(id);
				} else {
					s.writeValue(2);
					s.writeValue(value.image.buffer.data.buffer);
					s.writeValue(value.image.buffer.width);
					s.writeValue(value.image.buffer.height);
					s.writeValue(value.image.buffer.bitsPerPixel);
					s.writeValue(value.image.buffer.format);
					s.writeValue(value.transparent);
				}
			},
			deserialize: (cls:Class<Dynamic>, s:DeserializerImpl) -> {
				return switch (s.readValue()) {
					case 1:
						var id:Int = s.readValue();
						getBitmapDataById != null ? getBitmapDataById(id) : null;
					case 2:
						var buffer = s.readValue();
						var width = s.readValue();
						var height = s.readValue();
						var bitsPerPixel = s.readValue();
						var format = s.readValue();
						var transparent = s.readValue();
						var imageBuffer = new lime.graphics.ImageBuffer(lime.utils.UInt8Array.fromBytes(buffer), width, height, bitsPerPixel, format);
						BitmapData.fromImage(new Image(imageBuffer), transparent);
					default:
						null;
				}
			}
		});

		opts.addHandler(Context3DGraphicsBuffer, {
			serialize: (value:Context3DGraphicsBuffer, s:SerializerImpl) -> {
				s.writeValue(value.length);
				s.writeValue(value.__triVertexPosition);
				if (value.__triVertexPosition > 0) {
					s.writeValue(value.__triVertexData.buffer.slice(0, value.__triVertexPosition * 4));
					s.writeValue(value.__triIndexPosition);
					s.writeValue(value.__triIndexData.data.buffer.slice(0, value.__triIndexPosition * value.__triIndexData.__bytesPerElement));
					s.writeValue(value.__triIndexData.__bytesPerElement);
				}
				s.writeValue(value.__lineVertexPosition);
				if (value.__lineVertexPosition > 0) {
					s.writeValue(value.__lineVertexData.buffer.slice(0, value.__lineVertexPosition * 4));
					s.writeValue(value.__lineIndexPosition);
					s.writeValue(value.__lineIndexData.data.buffer.slice(0, value.__lineIndexPosition * value.__lineIndexData.__bytesPerElement));
					s.writeValue(value.__lineIndexData.__bytesPerElement);
				}
				s.writeValue(value.numTris);
				s.writeValue(value.numTriVertices);
				s.writeValue(value.numLines);
				s.writeValue(value.numWires);
				s.writeValue(value.triCulling);
				s.writeValue(value.fill);
				s.writeValue(value.bounds);
				s.writeValue(value.uv);
				s.writeValue(value.lineThickness);
				s.writeValue(value.selfIntersecting);
			},
			deserialize: (cls:Class<Dynamic>, s:DeserializerImpl) -> {
				var value = new Context3DGraphicsBuffer(null);
				value.length = s.readValue();
				value.__triVertexPosition = s.readValue();
				if (value.__triVertexPosition > 0) {
					value.__triVertexData = Float32Array.fromBytes(s.readValue());
					value.__triIndexPosition = s.readValue();
					value.__triIndexData = IndexArray.fromBytes(s.readValue(), s.readValue());
				}
				value.__lineVertexPosition = s.readValue();
				if (value.__lineVertexPosition > 0) {
					value.__lineVertexData = Float32Array.fromBytes(s.readValue());
					value.__lineIndexPosition = s.readValue();
					value.__lineIndexData = IndexArray.fromBytes(s.readValue(), s.readValue());
				}
				value.numTris = s.readValue();
				value.numTriVertices = s.readValue();
				value.numLines = s.readValue();
				value.numWires = s.readValue();
				value.triCulling = s.readValue();
				value.fill = s.readValue();
				value.bounds = s.readValue();
				value.uv = s.readValue();
				value.lineThickness = s.readValue();
				value.selfIntersecting = s.readValue();
				return value;
			}
		});

		opts.addHandler(Context3DGraphicsBufferSet, {
			serialize: (value:Context3DGraphicsBufferSet, s:SerializerImpl) -> {
				s.writeValue(value.lods);
				s.writeValue(value.buffers);
				s.writeValue(value.bounds);
				s.writeValue(value.boundsExStroke);
			},
			deserialize: (cls:Class<Dynamic>, s:DeserializerImpl) -> {
				return new Context3DGraphicsBufferSet(s.readValue(), s.readValue(), s.readValue(), s.readValue());
			}
		});

		opts.addHandler(Context3DFill, {
			serialize: (value:Context3DFill, s:SerializerImpl) -> {
				s.writeValue(value.color);
				s.writeValue(value.bitmapSmooth);
				s.writeValue(value.bitmapRepeat);
				s.writeValue(value.matrix);
				s.writeValue(value.gradient);
				s.writeValue(value.bitmap);
			},
			deserialize: (cls:Class<Dynamic>, s:DeserializerImpl) -> {
				var value = new Context3DFill();
				value.color = s.readValue();
				value.bitmapSmooth = s.readValue();
				value.bitmapRepeat = s.readValue();
				value.matrix = s.readValue();
				value.gradient = s.readValue();
				value.bitmap = s.readValue();
				return value;
			}
		});

		var elements:Array<Dynamic> = [XFLTextField, XFLBitmapInstance, XFLSymbolInstance, XFLGroup, XFLShape];
		var fills:Array<Dynamic> = [XFLSolidFill, XFLBitmapFill, XFLGradientFill];
		var tweens:Array<Dynamic> = [XFLShapeTween, XFLMotionTween, XFLClassicTween];
		for (element in elements)
			opts.addHandler(element, {create: () -> Type.createInstance(element, [])});
		for (fill in fills)
			opts.addHandler(fill, {create: () -> Type.createInstance(fill, [])});
		for (tween in tweens)
			opts.addHandler(tween, {create: () -> Type.createInstance(tween, [])});

		_serializerOptions = opts;
		#end
	}

	// =========================================================================
	// Helpers (unchanged)
	// =========================================================================

	private function _xflMatrixToOpenFlMatrix(matrix:XFLMatrix, m:Matrix):Matrix {
		m.a = matrix.a;
		m.b = matrix.b;
		m.c = matrix.c;
		m.d = matrix.d;
		m.tx = matrix.tx;
		m.ty = matrix.ty;
		return m;
	}

	private function _xflPointToOpenFlPoint(point:XFLPoint, p:Point):Point {
		p.x = point.x;
		p.y = point.y;
		return p;
	}

	private function _xflColorTransformToOpenFlColorTransform(colorTransform:XFLColorTransform, c:ColorTransform):ColorTransform {
		c.redMultiplier = colorTransform.redMultiplier;
		c.greenMultiplier = colorTransform.greenMultiplier;
		c.blueMultiplier = colorTransform.blueMultiplier;
		c.alphaMultiplier = colorTransform.alphaMultiplier;
		c.redOffset = colorTransform.redOffset;
		c.greenOffset = colorTransform.greenOffset;
		c.blueOffset = colorTransform.blueOffset;
		c.alphaOffset = colorTransform.alphaOffset;
		return c;
	}

	private function _xflRectToOpenFlRect(rect:XFLRectangle, out:Rectangle):Rectangle {
		out.setTo(rect.x, rect.y, rect.width, rect.height);
		return out;
	}

	private function _getFilterClass(filterType:XFLFilterType):Class<BitmapFilter> {
		return switch (filterType) {
			case BLUR: BlurFilter;
			case DROP_SHADOW: DropShadowFilter;
			case GLOW: GlowFilter;
			case BEVEL: BevelFilter;
			case GRADIENT_GLOW, GRADIENT_BEVEL, ADJUST_COLOR: null;
			default: null;
		}
	}

	private function _createFilter(filterType:XFLFilterType):BitmapFilter {
		return switch (filterType) {
			case BLUR: new BlurFilter();
			case DROP_SHADOW: new DropShadowFilter();
			case GLOW: new GlowFilter();
			case BEVEL: new BevelFilter();
			case GRADIENT_GLOW, GRADIENT_BEVEL, ADJUST_COLOR:
				trace("filter not implemented: " + Type.enumConstructor(filterType));
				null;
			default: null;
		}
	}

	private function _mapToObject(map:Map<String, Dynamic>):Dynamic {
		var obj:Dynamic = {};
		for (k in map.keys())
			Reflect.setField(obj, k, map.get(k));
		return obj;
	}

	private function _setTransform(obj:DisplayObject, m:XFLMatrix):Void {
		var matrix = #if flash new Matrix() #else Matrix.__pool.get() #end;
		if (m != null)
			matrix.setTo(m.a, m.b, m.c, m.d, m.tx, m.ty);
		obj.transform.matrix = matrix;
		#if !flash Matrix.__pool.release(matrix); #end
	}

	private function _setColorTransform(obj:DisplayObject, ct:XFLColorTransform):Void {
		var colorTransform = #if flash new ColorTransform() #else ColorTransform.__pool.get() #end;
		if (ct != null) {
			colorTransform.alphaMultiplier = ct.alphaMultiplier;
			colorTransform.redMultiplier = ct.redMultiplier;
			colorTransform.greenMultiplier = ct.greenMultiplier;
			colorTransform.blueMultiplier = ct.blueMultiplier;
			colorTransform.redOffset = ct.redOffset;
			colorTransform.greenOffset = ct.greenOffset;
			colorTransform.blueOffset = ct.blueOffset;
			colorTransform.alphaOffset = ct.alphaOffset;
		}
		obj.transform.colorTransform = colorTransform;
		#if !flash ColorTransform.__pool.release(colorTransform); #end
	}

	private function _setFilters(obj:DisplayObject, xflFilters:Array<XFLFilter>):Void {
		if ((xflFilters == null || xflFilters.length == 0) && (obj.filters == null || obj.filters.length == 0))
			return;
		var newFilters:Array<BitmapFilter> = [];
		var oldFilters = obj.filters;
		if (xflFilters != null) {
			for (f in xflFilters) {
				var newFilter:BitmapFilter = null;
				var filterClass = _getFilterClass(f.type);
				for (i in 0...oldFilters.length) {
					var of = oldFilters[i];
					if (Std.isOfType(of, filterClass)) {
						newFilter = of;
						oldFilters.splice(i, 1);
						break;
					}
				}
				if (newFilter == null)
					newFilter = _createFilter(f.type);

				for (key in f.params.keys()) {
					var value = f.params.get(key);
					if (colorRegExPattern.match(key))
						value = Utils.hexStringToInt(value);
					Reflect.setProperty(newFilter, key, value);
				}
				newFilters.push(newFilter);
			}
		}
		obj.filters = newFilters;
	}
}

@:access(openfl.display.DisplayObject)
@:access(openfl.display.MovieClip)
@:access(openfl.geom.ColorTransform)
@:access(openfl.geom.Matrix)
@:access(xfl.factory.OpenFlFactory)
@:access(openfl.geom.Transform)
class XFLTimelineSampler {
	public var sampledFrame(default, null):Float = 1;

	/** Set once an XFL VISIBLE action runs; parent instance visibility must not override it. */
	public var visibleFromAction:Null<Bool> = null;
	public var startFrame(get, set):Int;
	public var endFrame(get, set):Int;
	public var loopMode:TimelineLoopMode = LOOP;

	var _factory:OpenFlFactory;
	var _timeline:XFLTimeline;
	var _sprite:Sprite;
	var _frameDisplayObjects:Array<FrameDisplayObject> = [];
	var _layers:Array<XFLLayer>;
	var _hasSampled:Bool = false;
	var _lastActionFrame:Int = -1;
	var __startFrame:Int = 1;
	var __endFrame:Int = 1;

	static private var tempMatrix:Matrix = new Matrix();
	static private var tempColorTransform:ColorTransform = new ColorTransform();

	static private var tempXFLMatrix1:XFLMatrix = new XFLMatrix();
	static private var tempXFLMatrix2:XFLMatrix = new XFLMatrix();
	static private var tempXFLPoint:XFLPoint = new XFLPoint();

	public function new(factory:OpenFlFactory, timeline:XFLTimeline, sprite:Sprite) {
		_factory = factory;
		_timeline = timeline;
		_sprite = sprite;
		__startFrame = 1;
		__endFrame = timeline.duration;
	}

	private inline function get_startFrame():Int {
		return __startFrame;
	}

	private function set_startFrame(value:Int):Int {
		__startFrame = Std.int(Math.max(1, Math.min(value, _timeline.duration)));
		if (__endFrame < __startFrame)
			__endFrame = __startFrame;
		return __startFrame;
	}

	private inline function get_endFrame():Int {
		return __endFrame;
	}

	private function set_endFrame(value:Int):Int {
		if (value <= 0)
			value = _timeline.duration;
		__endFrame = Std.int(Math.max(1, Math.min(value, _timeline.duration)));
		if (__endFrame < __startFrame)
			__startFrame = __endFrame;
		return __endFrame;
	}

	private function _mapFrame(frame:Float):Float {
		var start:Float = __startFrame;
		var end:Float = __endFrame;
		var len = end - start + 1;
		if (len <= 0)
			return Math.max(1, Math.min(frame, _timeline.duration));

		switch (loopMode) {
			case LOOP:
				if (frame < start || frame > end)
					frame = start + _positiveMod(frame - start, len);
			case LOOP_REVERSE:
				if (frame < start || frame > end) {
					var span = end - start;
					if (span <= 0)
						frame = start;
					else {
						var p = _positiveMod(frame - start, span * 2);
						frame = p <= span ? start + p : end - (p - span);
					}
				}
			case _:
				frame = Math.max(start, Math.min(frame, end));
		}
		return Math.max(1, Math.min(frame, _timeline.duration));
	}

	private static inline function _positiveMod(v:Float, m:Float):Float {
		return ((v % m) + m) % m;
	}

	private function _sortObjectsByDepth(a:FrameDisplayObject, b:FrameDisplayObject):Int {
		return a.depth - b.depth;
	}

	public function sample(f:Float):Void {
		f = _mapFrame(f);
		if (_hasSampled && f == sampledFrame)
			return;
		sampledFrame = f;
		_hasSampled = true;
		// XFL actions are entry actions: run them once when the playhead enters
		// a new integer frame, not on every float sample within that frame.
		var actionFrame = Math.floor(f);
		if (actionFrame != _lastActionFrame) {
			_lastActionFrame = actionFrame;
			_runFrameActions(actionFrame);
		}

		var depth = 0;
		var containerDirty:Bool = false;
		var fInt = Std.int(f);

		// detect if object has been moved or altered with script between frames, mark as altered and disable timeline updates.
		// add function to restore timeline updates.

		for (layer in _timeline.layers) {
			var frame = layer.getFrameAt1(fInt);
			if (frame == null)
				continue;

			var d:Float = frame.duration;
			// 0 - 1 represents the percentage of the tween that has been completed
			var t = Utils.clamp((f - 1 - frame.index) / d);
			var objectsOnLayer:Array<FrameDisplayObject> = [];
			for (e in frame.elements) {
				if (e == null)
					continue;
				var o = _getFrameDisplayObject(e);
				var isNew = o == null;
				if (o == null) {
					o = new FrameDisplayObject();
					o.displayObject = _factory._createDisplayObjectFromXFLElement(e);
					if (Std.isOfType(o.displayObject, IXFLTimelineDisplayObject))
						o.timelineObject = cast o.displayObject;

					o.element = e;
					if (Std.isOfType(e, XFLSymbolInstance)) {
						o.symbol = _factory._document.getSymbolById(cast(e, XFLSymbolInstance).symbolId);
					}
					_frameDisplayObjects.push(o);
				}

				// var state = new FastHash();
				// state += o.displayObject.transform.colorTransform;
				// state += o.displayObject.transform.matrix;
				// var filters = o.displayObject.filters;
				// var blendMode = o.displayObject.blendMode;

				// var userModified = !isNew && (o.lastState != state || o.lastFilters != filters || o.lastBlendMode != blendMode);
				// if (userModified) {
				// 	frameDisplayObjects.remove(o);
				// } else {
				if (o.lastFrame != frame) {
					if (o.timelineObject != null && o.timelineObject.xflTimeline != null && o.timelineObject.xflTimeline.visibleFromAction != null)
						o.visibilityOwnedByTimeline = true;
					_factory._applyElementAttributes(o.displayObject, e, !o.visibilityOwnedByTimeline);
				}
				if (o.depth != depth) {
					o.depth = depth;
					containerDirty = true;
				}

				objectsOnLayer.push(o);
				o.lastFrame = frame;
				o.used = true;
				o.element = e;
				depth++;
				// }
				// o.lastState = state;
				// o.lastFilters = filters;
				// o.lastBlendMode = blendMode;
			}

			if (frame.tween != null) {
				var tween = frame.tween;
				var nextFrame = frame.next;
				if (nextFrame != null) {
					switch (tween.type) {
						case CLASSIC:
							var classicTween:XFLClassicTween = cast tween;
							var firstSymbolInstance = frame.firstSymbolInstance;
							var evaluatedXFLSymbolInstance = classicTween.evaluate(firstSymbolInstance, nextFrame.firstSymbolInstance, t);
							var o = _getFrameDisplayObject(firstSymbolInstance, false);
							_factory._setTransform(o.displayObject, evaluatedXFLSymbolInstance.matrix);
							_factory._setColorTransform(o.displayObject, evaluatedXFLSymbolInstance.colorTransform);
							_factory._setFilters(o.displayObject, evaluatedXFLSymbolInstance.filters);
						case MOTION:
							// todo
						case SHAPE:
							var shapeTween:XFLShapeTween = cast tween;
							var firstShape = frame.firstShape;
							var evaluatedXFLShape = shapeTween.evaluate(firstShape, nextFrame.firstShape, t);
							var evalShape:Shape2 = cast _factory._createDisplayObjectFromXFLElement(evaluatedXFLShape);
							var o = _getFrameDisplayObject(firstShape, false);
							var targetShape:Shape2 = cast o.displayObject;
							targetShape.graphics.clear();
							targetShape.graphics.drawGraphicsData(evalShape.graphics.readGraphicsData());
						default:
					}
				}
			}
			if (layer.layerType == MASK) {
				var firstElement = frame.firstElement;
				var maskObject = firstElement != null ? _getFrameDisplayObject(firstElement, false) : null;
				var maskDisplayObject = maskObject?.displayObject;
				if (maskDisplayObject != null) {
					#if !flash
					maskDisplayObject.__isMask = true; // in case mask has no children to set this.
					#end
				}
				for (layer2 in layer.children) {
					var frame2 = layer2.getFrameAt1(fInt);
					for (fo in _frameDisplayObjects) {
						if (fo.lastFrame == frame2) {
							#if (!flash && openfl >= "9.5.0")
							fo.displayObject.clippingLayer = maskDisplayObject;
							#else
							fo.displayObject.mask = maskDisplayObject;
							#end
						}
					}
				}
			}
		}

		var i = 0;
		while (i < _frameDisplayObjects.length) {
			var o = _frameDisplayObjects[i];
			if (!o.used) {
				_frameDisplayObjects.splice(i, 1);
				// if (o.displayObject.parent == sprite)
				_sprite.removeChild(o.displayObject);
				continue;
			}
			o.used = false;
			i++;
		}

		if (containerDirty) {
			_frameDisplayObjects.sort(_sortObjectsByDepth);
			var depth = 0;
			for (o in _frameDisplayObjects) {
				_sprite.addChildAt(o.displayObject, depth);
				depth++;
			}
		}
	}

	private function _runFrameActions(frame:Int):Void {
		for (layer in _timeline.layers) {
			var xflFrame = layer.getFrameAt1(frame);
			if (xflFrame?.actions != null) {
				for (action in xflFrame.actions) {
					switch (action) {
						case STOP:
							cast(_sprite, MovieClip).stop();
						case VISIBLE(v):
							visibleFromAction = v;
							_sprite.visible = v;
					}
				}
			}
		}
	}

	private function _getFrameDisplayObject(e:XFLElement, skipUsed:Bool = true):FrameDisplayObject {
		var o:FrameDisplayObject = null;
		for (o2 in _frameDisplayObjects) {
			if (skipUsed && o2.used)
				continue;
			if (o2.element == e) {
				o = o2;
				break;
			}
		}

		// Finds objects on adjacent keyframes.
		if (o == null && Std.isOfType(e, XFLSymbolInstance)) {
			var symbol = _factory._document.getSymbolById(cast(e, XFLSymbolInstance).symbolId);
			for (o2 in _frameDisplayObjects) {
				if (skipUsed && o2.used)
					continue;
				if (o2.symbol == symbol && o2.lastFrame.layer == e.frame.layer) {
					o = o2;
					break;
				}
			}
		}

		return o;
	}
}

class FrameDisplayObject {
	public var displayObject:DisplayObject;
	public var symbol:XFLSymbol;
	public var lastFrame:XFLFrame;
	public var element:XFLElement;
	public var timelineObject:IXFLTimelineDisplayObject = null;
	public var visibilityOwnedByTimeline:Bool = false;
	public var used:Bool = false;
	public var depth:Int = -1;
	// public var lastState:FastHash = new FastHash();
	// public var lastFilters:Array<BitmapFilter>;
	// public var lastBlendMode:BlendMode;
	public var userModified:Bool;

	public function new() {}
}

enum abstract TimelineLoopMode(Null<Int>) {
	public var LOOP = 0;
	public var LOOP_REVERSE = 1;
	public var PLAY_ONCE = 2;
	public var PLAY_ONCE_REVERSE = 3;

	@:from private static function fromString(value:String):TimelineLoopMode {
		return switch (value) {
			case "loop": LOOP;
			case "loopReverse": LOOP_REVERSE;
			case "playOnce": PLAY_ONCE;
			case "playOnceReverse": PLAY_ONCE_REVERSE;
			default: null;
		}
	}

	@:to private function toString():String {
		return switch (cast this : TimelineLoopMode) {
			case TimelineLoopMode.LOOP: "loop";
			case TimelineLoopMode.LOOP_REVERSE: "loopReverse";
			case TimelineLoopMode.PLAY_ONCE: "playOnce";
			case TimelineLoopMode.PLAY_ONCE_REVERSE: "playOnceReverse";
			default: null;
		}
	}
}

interface IXFLElementDisplayObject {
	var __xflElement(default, null):XFLElement; // always present
}

interface IXFLDefinitionDisplayObject extends IXFLElementDisplayObject {
	var __xflDefinition(default, null):XFLDefinition; // present iff the class has a library definition
}

interface IXFLTimelineDisplayObject extends IXFLElementDisplayObject {
	var xflTimeline(get, never):XFLTimelineSampler;
}

class XFLMovieClipTimeline extends Timeline {
	public function new() {
		super();
	}
}

@:access(openfl.display.MovieClip)
@:access(xfl.factory.XFLTimelineSampler)
class MovieClip2 extends #if flash openfl.display.MovieClip.MovieClip2 #else openfl.display.MovieClip #end implements IXFLDefinitionDisplayObject implements IXFLTimelineDisplayObject {
	public var __xflDefinition(default, null):XFLSymbol;
	public var __xflElement(default, null):XFLSymbolInstance;
	public var __xflTimeline:XFLTimelineSampler;
	public var xflTimeline(get, never):XFLTimelineSampler;

	public inline function get_xflTimeline():XFLTimelineSampler {
		return __xflTimeline;
	}

	#if !flash
	public var sampledFrame(get, never):Float;
	public var currentFrameFloat(get, never):Float;

	inline function get_sampledFrame():Float {
		return __xflTimeline != null ? __xflTimeline.sampledFrame : currentFrame;
	}

	inline function get_currentFrameFloat():Float {
		return sampledFrame;
	}

	public function sample(frame:Float):Void {
		if (__xflTimeline != null)
			__xflTimeline.sample(frame);
	}

	private function _resolveFrame(frame:Dynamic):Float {
		if (frame == null)
			return currentFrame;
		if (Std.isOfType(frame, Int) || Std.isOfType(frame, Float))
			return cast frame;
		if (Std.isOfType(frame, String)) {
			var label:String = cast frame;
			for (frameLabel in currentLabels) {
				if (frameLabel.name == label)
					return frameLabel.frame;
			}
			throw 'Frame label not found: $label for ${Utils.__getXFLDefinitonName(this)}';
		}
		throw 'Invalid frame reference: $frame for ${Utils.__getXFLDefinitonName(this)}';
	}

	override public function gotoAndStop(frame:#if (haxe_ver >= "3.4.2") Any #else Dynamic #end, scene:String = null):Void {
		var f = _resolveFrame(cast frame);
		super.gotoAndStop(Math.floor(f), scene);
		sample(f);
	}

	override public function gotoAndPlay(frame:#if (haxe_ver >= "3.4.2") Any #else Dynamic #end, scene:String = null):Void {
		var f = _resolveFrame(cast frame);
		super.gotoAndPlay(Math.floor(f), scene);
		sample(f);
	}

	override public function nextFrame():Void {
		super.nextFrame();
		sample(currentFrame);
	}

	override public function prevFrame():Void {
		super.prevFrame();
		sample(currentFrame);
	}

	override public function play():Void {
		super.play();
		sample(currentFrame);
	}

	override public function stop():Void {
		super.stop();
		sample(currentFrame);
	}

	@:noCompletion private override function __enterFrame(deltaTime:Int):Void {
		super.__enterFrame(deltaTime);
		if (__xflTimeline != null && isPlaying)
			__xflTimeline.sample(currentFrame);
	}
	#end
}

class SimpleButton2 extends SimpleButton implements IXFLDefinitionDisplayObject {
	public var __xflDefinition(default, null):XFLSymbol;
	public var __xflElement(default, null):XFLSymbolInstance;
}

class Sprite2 extends Sprite implements IXFLDefinitionDisplayObject implements IXFLTimelineDisplayObject {
	public var __xflDefinition(default, null):XFLSymbol;
	public var __xflElement(default, null):XFLSymbolInstance;
	public var __xflTimeline(default, set):XFLTimelineSampler;
	public var xflTimeline(get, never):XFLTimelineSampler;

	function set___xflTimeline(value:XFLTimelineSampler):XFLTimelineSampler {
		__xflTimeline = value;
		return value;
	}

	public inline function get_xflTimeline():XFLTimelineSampler {
		return __xflTimeline;
	}
}

class Bitmap2 extends Bitmap implements IXFLDefinitionDisplayObject {
	public var __xflDefinition(default, null):XFLBitmap;
	public var __xflElement(default, null):XFLBitmapInstance;
}

class Shape2 extends Shape implements IXFLElementDisplayObject {
	public var __xflElement(default, null):XFLShape;
}

class TextField2 extends TextField implements IXFLElementDisplayObject {
	public var __xflElement(default, null):XFLTextField;
}

class DisplayObject2 extends DisplayObject implements IXFLElementDisplayObject {
	public var __xflElement(default, null):XFLElement;
}

class Group extends Sprite implements IXFLElementDisplayObject {
	public var __xflElement(default, null):XFLGroup;
}

class ExportBitmap {
	public var bitmap:BitmapData;
	public var x:Float;
	public var y:Float;

	public function new(bitmap:BitmapData, x:Float, y:Float) {
		this.bitmap = bitmap;
		this.x = x;
		this.y = y;
	}
}

private class Utils {
	public static function __getXFLDefinitonName(displayObject:DisplayObject):String {
		var def:XFLDefinition = null;
		var name:String = null;
		if (Std.isOfType(displayObject, IXFLDefinitionDisplayObject)) {
			def = cast cast(displayObject, IXFLDefinitionDisplayObject).__xflDefinition;
			name = def.name;
		} else {
			name = 'unknown';
		}
		return name;
	}
}

@:access(openfl.display.DisplayObject)
@:access(openfl.geom.Matrix)
@:access(openfl.display.Graphics)
class ShapeBuffer {
	#if !flash
	public var cachedBuffer:Context3DGraphicsBufferSet;
	#end
	public var commands:DrawCommandBuffer;

	public function new(g:Graphics, lods:Array<Float>) {
		#if !flash
		var buffers:Array<Context3DGraphicsBuffer> = [];
		var owner = g.__owner;
		for (lod in lods) {
			owner.__worldTransform.a = owner.__worldTransform.d = lod;
			owner.__renderTransform.a = owner.__renderTransform.d = lod;
			g.__update(Matrix.__identity, 1.0);
			buffers.push(Context3DGraphics.buildBuffer(g));
		}
		cachedBuffer = new Context3DGraphicsBufferSet(lods, buffers, g.__bounds, g.__boundsExStroke);
		commands = g.__commands;
		#end
	}

	public function applyToGraphics(g:Graphics) {
		#if flash
		commands.applyToGraphics(g);
		#else
		g.__cachedBuffer = cachedBuffer;
		g.__commands = commands;
		#end
	}
}
