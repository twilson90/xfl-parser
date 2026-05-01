package xfl.factory;

import xfl.XFLDocument;
import openfl.display.Timeline;
import openfl.display.SimpleButton;
import openfl.display.DisplayObjectContainer;
import openfl.display.BitmapData;
import openfl.display.Bitmap;
import openfl.display.DisplayObject;
import openfl.display.Sprite;
import openfl.display.Scene;
import openfl.display.FrameLabel;
import openfl.display.Shape;
import openfl.display.BlendMode;
import openfl.display.MovieClip;
import openfl.display.InterpolationMethod;
import openfl.display.SpreadMethod;
import openfl.display.GradientType;
import openfl.display._internal.IBitmapDrawableType;
import openfl.display.LineScaleMode;
import openfl.display.CapsStyle;
import openfl.display.JointStyle;
import openfl.text.TextField;
import openfl.text.TextFormat;
import openfl.text.TextFieldAutoSize;
import openfl.geom.Matrix;
import openfl.geom.ColorTransform;
import openfl.geom.Rectangle;
import openfl.filters.BevelFilter;
import openfl.filters.BitmapFilter;
import openfl.filters.BlurFilter;
import openfl.filters.GlowFilter;
import openfl.filters.DropShadowFilter;

using StringTools;

@:access(openfl.geom.ColorTransform)
@:access(openfl.display.DisplayObject)
@:access(openfl.text.Font)
@:access(openfl.geom.Matrix)
class OpenFlFactory {
	public var bitmaps:Map<String, BitmapData> = new Map<String, BitmapData>();
	public var xfl:XFLDocument;
	public var excludeHiddenLayers:Bool = true;
	public var createHandlers:Array<(DisplayObject, IBitmapDrawableType) -> DisplayObject> = [];

	static private var tempMatrix:Matrix = new Matrix();
	static private var tempColorTransform:ColorTransform = new ColorTransform();
	static private var tempRect:Rectangle = new Rectangle();
	static private var emptyFilterArray:Array<BitmapFilter> = [];
	static private var colorRegExPattern = ~/color/i;

	public function new(xfl:XFLDocument) {
		this.xfl = xfl;
	}

	public function createScene(name:String = null):MovieClip {
		var movieClip = new MovieClip();
		var xflTimeline = name == null ? xfl.timeline : xfl.getTimeline(name);
		var timeline = new Timeline2(this, xflTimeline);
		movieClip.attachTimeline(timeline);
		return movieClip;
	}

	public function createButton(name:String):SimpleButton {
		var xflSymbol = xfl.getSymbol(name);
		var upState:DisplayObject = null;
		var overState:DisplayObject = null;
		var downState:DisplayObject = null;
		var hitTestState:DisplayObject = null;
		for (i in 0...xflSymbol.timeline.duration) {
			var frameSprite = new Sprite();
			var elements = xflSymbol.timeline.getElements(i);
			for (element in elements) {
				frameSprite.addChild(createDisplayObjectFromElement(element));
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
		var button = new SimpleButton(upState, overState, downState, hitTestState);
		return button;
	}

	public function createMovieClip(name:String):MovieClip {
		var movieClip = new MovieClip();
		var xflSymbol = xfl.getSymbol(name);
		var timeline = new Timeline2(this, xflSymbol.timeline);
		movieClip.attachTimeline(timeline);
		return movieClip;
	}

	public function createSprite(name:String):Sprite {
		var sprite = new Sprite();
		var xflSymbol = xfl.getSymbol(name);
		var timeline = new Timeline2(this, xflSymbol.timeline);
		timeline.initializeSprite(sprite);
		return sprite;
	}

	public function createGraphic(name:String, firstFrame:Int = 0, lastFrame:Int = -1, loop:XFLSymbolLoop = LOOP):MovieClip {
		var movieClip = new MovieClip();
		var xflSymbol = xfl.getSymbol(name);
		var timeline = new Timeline2(this, xflSymbol.timeline, firstFrame, lastFrame, loop);
		movieClip.attachTimeline(timeline);
		return movieClip;
	}

	public function createBitmap(name:String):Bitmap {
		var xflBitmap = xfl.getBitmap(name);
		var bitmap = new Bitmap(getBitmapData(xflBitmap));
		return bitmap;
	}

	public function createDisplayObjectFromElement(element:XFLElement):DisplayObject {
		var curr:DisplayObject = null;
		switch (element.type) {
			case SYMBOL_INSTANCE:
				var symbolInstance:XFLSymbolInstance = cast element;
				var symbol = symbolInstance.symbol;
				switch (symbolInstance.symbolType) {
					case MOVIE_CLIP:
						curr = createMovieClip(symbol.name);
					case GRAPHIC:
						curr = createGraphic(symbol.name, symbolInstance.firstFrame, symbolInstance.lastFrame, symbolInstance.loop);
					case BUTTON:
						curr = createButton(symbol.name);
				}
				if (symbol.scale9Grid != null) {
					curr.scale9Grid = xflRectToOpenFlRect(symbol.scale9Grid, tempRect);
				}
			case BITMAP_INSTANCE:
				var bitmapInstance:XFLBitmapInstance = cast element;
				var bitmapData = getBitmapData(bitmapInstance.bitmap);
				var bitmap = new Bitmap(bitmapData);
				curr = bitmap;
			case GROUP:
				var group:XFLGroup = cast element;
				var sprite = new Sprite();
				for (elem in group.elements) {
					sprite.addChild(createDisplayObjectFromElement(elem));
				}
				curr = sprite;
			case SHAPE:
				var shapeElement:XFLShape = cast element;
				var shape = new Shape();
				for (edge in shapeElement.edges) {
					if (edge.hasFillStyle) {
						var fill = edge.fillStyle.fill;
						switch (fill.type) {
							case SOLID_FILL:
								var solid:XFLSolidFill = cast fill;
								shape.graphics.beginFill(Utils.hexStringToInt(solid.color), solid.alpha);
							case GRADIENT_FILL:
								var gradient:XFLGradientFill = cast fill;
								var gradientType:GradientType = switch (gradient.gradientType) {
									case LINEAR: LINEAR;
									case RADIAL: RADIAL;
								};
								var spreadMethod:SpreadMethod = switch (gradient.spreadMethod) {
									case PAD: PAD;
									case REFLECT: REFLECT;
									case REPEAT: REPEAT;
								};
								var interpolationMethod:InterpolationMethod = switch (gradient.interpolationMethod) {
									case LINEAR_RGB: LINEAR_RGB;
									case RGB: RGB;
								};
								var matrix = xflMatrixToOpenFlMatrix(gradient.matrix, new Matrix());
								var colors = gradient.entries.map((e) -> Utils.hexStringToInt(e.color));
								var alphas = gradient.entries.map((e) -> e.alpha);
								var ratios = gradient.entries.map((e) -> Std.int(e.ratio * 255));
								shape.graphics.beginGradientFill(gradientType, colors, alphas, ratios, matrix, spreadMethod, interpolationMethod);
							case BITMAP_FILL:
								var bitmap:XFLBitmapFill = cast fill;
								var bitmapData = getBitmapData(bitmap.bitmap);
								var matrix = xflMatrixToOpenFlMatrix(bitmap.matrix, new Matrix());
								shape.graphics.beginBitmapFill(bitmapData, matrix, true, true);
						}
					}
					if (edge.hasLineStyle) {
						var lineStyle = edge.lineStyle;
						var fill = lineStyle.fill.fill;

						var scaleMode:LineScaleMode = switch (lineStyle.scaleMode) {
							case NONE: NONE;
							case NORMAL: NORMAL;
							case HORIZONTAL: HORIZONTAL;
							case VERTICAL: VERTICAL;
						};
						var caps:CapsStyle = switch (lineStyle.caps) {
							case NONE: NONE;
							case ROUND: ROUND;
							case SQUARE: SQUARE;
						};
						var joints:JointStyle = switch (lineStyle.joints) {
							case MITER: MITER;
							case ROUND: ROUND;
							case BEVEL: BEVEL;
						};

						switch (fill.type) {
							case SOLID_FILL:
								var solidFill:XFLSolidFill = cast fill;
								shape.graphics.lineStyle(lineStyle.weight, Utils.hexStringToInt(solidFill.color), solidFill.alpha, true, scaleMode, caps,
									joints, lineStyle.miterLimit);
							case GRADIENT_FILL:
								var gradientFill:XFLGradientFill = cast fill;
								shape.graphics.lineStyle(lineStyle.weight, 0, 1, true, scaleMode, caps, joints, lineStyle.miterLimit);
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
								var colors = gradientFill.entries.map((e) -> Utils.hexStringToInt(e.color));
								var alphas = gradientFill.entries.map((e) -> e.alpha);
								var ratios = gradientFill.entries.map((e) -> Std.int(e.ratio * 255));
								var matrix = xflMatrixToOpenFlMatrix(gradientFill.matrix, new Matrix());
								shape.graphics.lineGradientStyle(gradientType, colors, alphas, ratios, matrix, spreadMethod, interpolationMethod);
							case BITMAP_FILL:
								var bitmap:XFLBitmapFill = cast fill;
								var bitmapData = getBitmapData(bitmap.bitmap);
								var matrix = xflMatrixToOpenFlMatrix(bitmap.matrix, new Matrix());
								shape.graphics.lineStyle(lineStyle.weight, 0, 1, true, scaleMode, caps, joints, lineStyle.miterLimit);
								shape.graphics.lineBitmapStyle(bitmapData, matrix, true, true);
						}
					}
					for (command in edge.commands) {
						switch (command.type) {
							case MOVE_TO:
								shape.graphics.moveTo(command.values[0], command.values[1]);
							case LINE_TO:
								shape.graphics.lineTo(command.values[0], command.values[1]);
							case CURVE_TO:
								shape.graphics.curveTo(command.values[0], command.values[1], command.values[2], command.values[3]);
						}
					}
					if (edge.hasFillStyle) {
						shape.graphics.endFill();
					}
					if (edge.hasLineStyle) {
						shape.graphics.lineStyle();
					}
				}
				curr = shape;
			case TEXT_FIELD:
				var xflTextField:XFLTextField = cast element;
				var textField = new TextField();
				var textFormat = null;
				textField.width = xflTextField.width;
				textField.height = xflTextField.height;
				textField.text = xflTextField.text;
				for (xflTextFormat in xflTextField.textFormats) {
					textFormat = new TextFormat();
					// var font = Font.getFont(xflTextFormat.font);
					// if (font != null) {
					// 	var openFlFont:openfl.text.Font = null;
					// 	openFlFont = openfl.text.Font.__fontByName.get(font.familyName);
					// 	if (openFlFont == null) {
					// 		openFlFont = openfl.text.Font.fromFile(font.path);
					// 		openfl.text.Font.registerFont(openFlFont);
					// 	}
					// 	if (openFlFont != null) {
					// 		textFormat.font = openFlFont.fontName;
					// 	}
					// }
					textFormat.font = xflTextFormat.font;
					textFormat.align = xflTextFormat.alignment;
					textFormat.kerning = xflTextFormat.kerning;
					textFormat.rightMargin = Std.int(xflTextFormat.rightMargin);
					textFormat.leftMargin = Std.int(xflTextFormat.leftMargin);
					textFormat.letterSpacing = xflTextFormat.letterSpacing;
					textFormat.color = Utils.hexStringToInt(xflTextFormat.color);
					textFormat.indent = Std.int(xflTextFormat.indent);
					textField.setTextFormat(textFormat, xflTextFormat.beginIndex, xflTextFormat.endIndex);
				}
				if (textFormat != null)
					textField.defaultTextFormat = textFormat;

				switch (xflTextField.textFieldType) {
					case STATIC:
						textField.selectable = false;
					case INPUT:
						textField.type = INPUT;
					case DYNAMIC:
				}
				curr = textField;

			default:
				trace("Unsupported element type: " + element.type);
				curr = new DisplayObject();
		}

		for (handler in createHandlers) {
			curr = handler(curr, curr.__drawableType);
		}

		if (curr != null) {
			applyElementAttributes(curr, element);
		}
		return curr;
	}

	private function applyElementAttributes(curr:DisplayObject, element:XFLElement) {
		if (element.matrix == null) {
			tempMatrix.identity();
			curr.transform.matrix = tempMatrix;
		} else {
			curr.transform.matrix = xflMatrixToOpenFlMatrix(element.matrix, tempMatrix);
		}
		if (element.colorTransform == null) {
			tempColorTransform.__identity();
			curr.transform.colorTransform = tempColorTransform;
		} else {
			curr.transform.colorTransform = xflColorTransformToOpenFlColorTransform(element.colorTransform, tempColorTransform);
		}
		if (element.filters == null) {
			curr.filters = emptyFilterArray;
		} else {
			var filters = [];
			for (xflFilter in element.filters) {
				var filter = xflFilterToOpenFlFilter(xflFilter);
				if (filter != null) {
					filters.push(filter);
				}
			}
			curr.filters = filters;
		}

		if (element.type == SYMBOL_INSTANCE) {
			var instance:XFLSymbolInstance = cast element;
			if (instance.name != null) {
				curr.name = instance.name;
			}
			curr.visible = instance.visible;
			curr.blendMode = xflBlendModeToOpenFlBlendMode(instance.blendMode);
			curr.cacheAsBitmap = instance.cacheAsBitmap || instance.exportAsBitmap;
			#if (openfl >= "9.5.0")
			if (instance.metaData != null) {
				curr.metaData = mapToObject(instance.metaData);
			}
			#end

			#if openfljs
			Reflect.setField(sprite, displayObject.name, displayObject);
			#end
		}
	}

	private function getBitmapData(bitmap:XFLBitmap):BitmapData {
		var bitmapData = bitmaps.get(bitmap.externalFilePath);
		if (bitmapData == null) {
			bitmapData = BitmapData.fromFile(bitmap.externalFilePath);
			bitmaps.set(bitmap.externalFilePath, bitmapData);
		}
		return bitmapData;
	}

	public static function xflMatrixToOpenFlMatrix(matrix:XFLMatrix, m:Matrix):Matrix {
		m.a = matrix.a;
		m.b = matrix.b;
		m.c = matrix.c;
		m.d = matrix.d;
		m.tx = matrix.tx;
		m.ty = matrix.ty;
		return m;
	}

	public static function xflColorTransformToOpenFlColorTransform(colorTransform:XFLColorTransform, c:ColorTransform):ColorTransform {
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

	public static function xflRectToOpenFlRect(rect:XFLRectangle, out:Rectangle):Rectangle {
		out.setTo(rect.x, rect.y, rect.width, rect.height);
		return out;
	}

	public static function xflBlendModeToOpenFlBlendMode(blendMode:XFLBlendMode):BlendMode {
		switch (blendMode) {
			case NORMAL:
				return NORMAL;
			case LAYER:
				return LAYER;
			case DARKEN:
				return DARKEN;
			case MULTIPLY:
				return MULTIPLY;
			case LIGHTEN:
				return LIGHTEN;
			case SCREEN:
				return SCREEN;
			case OVERLAY:
				return OVERLAY;
			case HARDLIGHT:
				return HARDLIGHT;
			case ADD:
				return ADD;
			case SUBTRACT:
				return SUBTRACT;
			case DIFFERENCE:
				return DIFFERENCE;
			case INVERT:
				return INVERT;
			case ALPHA:
				return ALPHA;
			case ERASE:
				return ERASE;
		}
		return null;
	}

	public static function getFilterClass(filterType:XFLFilterType):Class<BitmapFilter> {
		switch (filterType) {
			case BLUR:
				return BlurFilter;
			case DROP_SHADOW:
				return DropShadowFilter;
			case GLOW:
				return GlowFilter;
			case BEVEL:
				return BevelFilter;
			case GRADIENT_GLOW, GRADIENT_BEVEL, ADJUST_COLOR:
				return null;
			default:
				return null;
		}
	}

	public static function createFilter(filterType:XFLFilterType):BitmapFilter {
		switch (filterType) {
			case BLUR:
				return new BlurFilter();
			case DROP_SHADOW:
				return new DropShadowFilter();
			case GLOW:
				return new GlowFilter();
			case BEVEL:
				return new BevelFilter();
			case GRADIENT_GLOW, GRADIENT_BEVEL, ADJUST_COLOR:
				return null;
			default:
				return null;
		}
	}

	public static function xflFilterToOpenFlFilter(xflFilter:XFLFilter, filter:BitmapFilter = null):BitmapFilter {
		if (xflFilter.params.get("isEnabled") == false) {
			return null;
		}
		filter = createFilter(xflFilter.type);
		if (filter != null) {
			for (key in xflFilter.params.keys()) {
				var value = xflFilter.params.get(key);
				if (colorRegExPattern.match(key)) {
					value = Utils.hexStringToInt(value);
				}
				Reflect.setProperty(filter, key, value);
			}
		}
		return filter;
	}

	public static function mapToObject(map:Map<String, Dynamic>):Dynamic {
		var obj:Dynamic = {};
		for (k in map.keys()) {
			Reflect.setField(obj, k, map.get(k));
		}
		return obj;
	}
}

@:access(openfl.display.DisplayObject)
@:access(openfl.display.MovieClip)
@:access(openfl.geom.ColorTransform)
@:access(openfl.geom.Matrix)
@:access(xfl.factory.OpenFlFactory)
class Timeline2 extends Timeline {
	var factory:OpenFlFactory;
	var timeline:XFLTimeline;
	var startFrame:Int;
	var endFrame:Int;
	var loop:XFLSymbolLoop;
	var sprite:Sprite;
	var isMovieClip:Bool;
	var instanceFields:Array<String>;
	var previousFrameIndex:Int = -1;
	var frameDisplayObjects:Array<FrameDisplayObject> = [];
	var masks:Map<XFLLayer, FrameLayerMask> = new Map<XFLLayer, FrameLayerMask>();
	var layerMask:XFLLayer = null;
	var isMask:Bool = false;
	var layers:Array<XFLLayer>;

	static private var tempMatrix:Matrix = new Matrix();
	static private var tempColorTransform:ColorTransform = new ColorTransform();

	public function new(factory:OpenFlFactory, timeline:XFLTimeline, startFrame:Int = 0, endFrame:Int = -1, loop:XFLSymbolLoop = LOOP,
			layerMask:XFLLayer = null) {
		super();

		this.factory = factory;
		this.timeline = timeline;

		if (endFrame == -1) {
			endFrame = timeline.duration - 1;
		}
		this.startFrame = startFrame;
		this.endFrame = endFrame;
		this.loop = loop;

		if (layerMask == null) {
			var filtered = [];
			for (layer in timeline.layers) {
				if (factory.excludeHiddenLayers && !layer.visible)
					continue;
				filtered.push(layer);
			}
			for (layer in filtered) {
				if (layer.layerType == MASK) {
					var layerMovieClip = new MovieClip();
					var layerTimeline = new Timeline2(factory, timeline, 0, timeline.duration, LOOP, layer);
					var frameLayerMask = new FrameLayerMask(layerMovieClip, layer);
					layerTimeline.attachMovieClip(layerMovieClip);
					masks.set(layer, frameLayerMask);
				}
			}
			this.layers = filtered;
		} else {
			this.layers = [layerMask];
			this.isMask = true;
		}

		var labels:Array<FrameLabel> = [];
		for (layer in layers) {
			for (frame in layer.frames) {
				if (frame.name != null) {
					labels.push(new FrameLabel(frame.name, frame.index));
				}
			}
		}
		labels.sort(sortLabelsByFrame);

		var numFrames = endFrame - startFrame + 1;
		scenes = [new Scene("", labels, numFrames)];
	}

	private function sortObjectsByDepth(a:FrameDisplayObject, b:FrameDisplayObject):Int {
		return a.depth - b.depth;
	}

	private function sortLabelsByFrame(a:FrameLabel, b:FrameLabel):Int {
		return a.frame - b.frame;
	}

	public override function enterFrame(currentFrameIndex1:Int):Void {
		if (timeline == null || currentFrameIndex1 == previousFrameIndex)
			return;

		var depth = 0;
		var containerDirty:Bool = false;

		for (layer in layers) {
			if (masks.exists(layer))
				continue;

			var resolvedFrameIndex = resolveFrame(currentFrameIndex1 - 1);

			var currFrame = layer.getFrameAt(resolvedFrameIndex);

			if (currFrame == null)
				continue;

			var firstSymbol:FrameDisplayObject = null;
			for (e in currFrame.elements) {
				var o = useFrameDisplayObject(e);
				if (o.lastFrame != currFrame) {
					factory.applyElementAttributes(o.displayObject, e);
					if (currFrame.layer.parentLayer != null && currFrame.layer.parentLayer.layerType == MASK) {
						var parentMask = masks.get(currFrame.layer.parentLayer);
						if (parentMask != null) {
							#if (openfl >= "9.5.0")
							o.displayObject.clippingLayer = parentMask.movieClip;
							#else
							o.displayObject.mask = parentMask.movieClip;
							#end
						} else {
							// layer must be hidden
						}
					}
				}
				if (o.symbol != null && firstSymbol == null) {
					firstSymbol = o;
				}
				if (o.depth != depth) {
					containerDirty = true;
				}
				o.lastFrame = currFrame;
				o.depth = depth;
				depth++;
			}

			if (currFrame.tweenType == "motion" && firstSymbol != null) {
				var target = firstSymbol.displayObject;
				var nextFrame = currFrame.next;
				var t = (resolvedFrameIndex - currFrame.index) / currFrame.duration;
				var e1 = currFrame.firstSymbolInstance;
				var e2 = nextFrame.firstSymbolInstance;
				if (e1 != null && e2 != null && e1.symbol == e2.symbol) {
					if (e1.matrix != null || e2.matrix != null || !target.transform.matrix.equals(Matrix.__identity)) {
						target.transform.matrix = lerpMatrix(e1.matrix, e2.matrix, t, tempMatrix);
					}
					if (e1.colorTransform != null || e2.colorTransform != null || !target.transform.colorTransform.__isDefault(false)) {
						target.transform.colorTransform = lerpColorTransform(e1.colorTransform, e2.colorTransform, t, tempColorTransform);
					}
					if (e1.filters != null || e2.filters != null || target.__filters != null) {
						target.filters = lerpFilters(e1.filters, e2.filters, t, target.__filters);
					}
				}
			}
		}

		var i = 0;
		while (i < frameDisplayObjects.length) {
			var o = frameDisplayObjects[i];
			if (!o.used) {
				frameDisplayObjects.splice(i, 1);
				if (o.displayObject.parent == sprite) {
					sprite.removeChild(o.displayObject);
				}
				continue;
			}
			o.used = false;
			i++;
		}

		if (containerDirty) {
			frameDisplayObjects.sort(sortObjectsByDepth);
			for (i in 0...frameDisplayObjects.length) {
				var o = frameDisplayObjects[i];
				sprite.addChildAt(o.displayObject, i);
			}
		}

		previousFrameIndex = currentFrameIndex1;
	}

	private function useFrameDisplayObject(e:XFLElement):FrameDisplayObject {
		var o:FrameDisplayObject = null;
		for (o2 in frameDisplayObjects) {
			if (o2.used)
				continue;
			if (o2.element == e) {
				o = o2;
				break;
			}
		}
		// find symbol with same instance and re-use it. What about frame?
		if (o == null && e.type == SYMBOL_INSTANCE) {
			var symbol = cast(e, XFLSymbolInstance).symbol;
			for (o2 in frameDisplayObjects) {
				if (o2.used)
					continue;
				if (o2.symbol == symbol) {
					o = o2;
					break;
				}
			}
		}
		if (o == null) {
			o = new FrameDisplayObject(factory.createDisplayObjectFromElement(e), e);
			frameDisplayObjects.push(o);
		}
		o.used = true;
		o.element = e;

		return o;
	}

	private function init(sprite:Sprite):Void {
		if (this.sprite == sprite)
			return;

		this.sprite = sprite;

		#if !openfljs
		instanceFields = Type.getInstanceFields(Type.getClass(sprite));
		#end

		enterFrame(1);
	}

	public override function initializeSprite(sprite:Sprite):Void {
		this.isMovieClip = false;
		init(sprite);
	}

	public override function attachMovieClip(movieClip:MovieClip):Void {
		this.isMovieClip = true;
		init(movieClip);
	}

	@:noCompletion private function __updateInstanceFields():Void {
		for (field in instanceFields) {
			var length = sprite.numChildren;
			for (i in 0...length) {
				var child = sprite.getChildAt(i);
				if (child.name == field) {
					Reflect.setField(sprite, field, child);
					break;
				}
			}
		}
	}

	#if hscript
	@:noCompletion private function __createScriptCallback(parser:Parser, scriptSource:String):MovieClip->Void {
		var program = parser.parseString(scriptSource);
		var interp = new Interp();

		return function(scope:MovieClip):Void {
			interp.variables.set("this", scope);
			interp.execute(program);
		};
	}
	#end

	#if js
	@:noCompletion private function __createScriptCallback(scriptSource:String):MovieClip->Void {
		var script = untyped untyped #if haxe4 js.Syntax.code #else __js__ #end ("eval({0})", "(function(){" + scriptSource + "})");
		return function(scope:MovieClip):Void {
			try {
				script.call(scope);
			} catch (e:Dynamic) {
				Log.info("Error evaluating frame script\n "
					+ e
					+ "\n"
					+ haxe.CallStack.exceptionStack().map(function(a) {
						return untyped a[2];
					}).join("\n")
					+ "\n"
					+ e.stack
					+ "\n"
					+ untyped script.toString());
			}
		};
	}
	#end

	public static inline function lerp(a:Float, b:Float, t:Float, ease:Float->Float = null):Float {
		if (ease != null)
			t = ease(t);
		return a + (b - a) * t;
	}

	public static function lerpMatrix(m1:XFLMatrix, m2:XFLMatrix, t:Float, ease:Float->Float = null, target:Matrix):Matrix {
		if (m1 == null)
			m1 = XFLMatrix.empty;
		if (m2 == null)
			m2 = XFLMatrix.empty;

		var a = lerp(m1.a, m2.a, t, ease);
		var b = lerp(m1.b, m2.b, t, ease);
		var c = lerp(m1.c, m2.c, t, ease);
		var d = lerp(m1.d, m2.d, t, ease);
		var tx = lerp(m1.tx, m2.tx, t, ease);
		var ty = lerp(m1.ty, m2.ty, t, ease);
		target.setTo(a, b, c, d, tx, ty);
		return target;
	}

	public static function lerpColorTransform(c1:XFLColorTransform, c2:XFLColorTransform, t:Float, ease:Float->Float = null,
			target:ColorTransform):ColorTransform {
		if (c1 == null)
			c1 = XFLColorTransform.empty;
		if (c2 == null)
			c2 = XFLColorTransform.empty;

		var ro = lerp(c1.redOffset, c2.redOffset, t, ease);
		var go = lerp(c1.greenOffset, c2.greenOffset, t, ease);
		var bo = lerp(c1.blueOffset, c2.blueOffset, t, ease);
		var ao = lerp(c1.alphaOffset, c2.alphaOffset, t, ease);
		var rm = lerp(c1.redMultiplier, c2.redMultiplier, t, ease);
		var gm = lerp(c1.greenMultiplier, c2.greenMultiplier, t, ease);
		var bm = lerp(c1.blueMultiplier, c2.blueMultiplier, t, ease);
		var am = lerp(c1.alphaMultiplier, c2.alphaMultiplier, t, ease);

		target.alphaMultiplier = am;
		target.redMultiplier = rm;
		target.greenMultiplier = gm;
		target.blueMultiplier = bm;
		target.redOffset = ro;
		target.greenOffset = go;
		target.blueOffset = bo;
		target.alphaOffset = ao;
		return target;
	}

	public static function lerpFilters(f1:Array<XFLFilter>, f2:Array<XFLFilter>, t:Float, ease:Float->Float = null,
			target:Array<BitmapFilter>):Array<BitmapFilter> {
		var newFilters:Array<BitmapFilter> = [];
		var used = new Map<XFLFilter, Bool>();

		if (f1 == null)
			f1 = [];
		if (f2 == null)
			f2 = [];

		for (a in f1) {
			var params1 = a.params;
			var params2:Map<String, Dynamic> = null;
			for (f in f2) {
				if (f.type != a.type || used.exists(f))
					continue;

				used.set(f, true);
				params2 = f.params;
				break;
			}
			newFilters.push(lerpFilter(params1, params2, t, ease, a.type, target));
		}

		// remaining
		for (b in f2) {
			if (used.exists(b))
				continue;

			newFilters.push(lerpFilter(null, b.params, t, ease, b.type, target));
		}
		return newFilters;
	}

	public static function lerpFilter(params1:Map<String, Dynamic>, params2:Map<String, Dynamic>, t:Float, ease:Float->Float = null, filterType:XFLFilterType,
			oldFilters:Array<BitmapFilter>):BitmapFilter {
		var allParams = new Map<String, Bool>();
		if (params1 != null) {
			for (key in params1.keys()) {
				allParams.set(key, true);
			}
		}
		if (params2 != null) {
			for (key in params2.keys()) {
				allParams.set(key, true);
			}
		}
		var filterClass:Class<BitmapFilter> = OpenFlFactory.getFilterClass(filterType);
		if (filterClass == null)
			return null;

		var filter:BitmapFilter = null;
		for (oldFilter in oldFilters) {
			if (Type.getClass(oldFilter) == filterClass) {
				filter = oldFilter;
				break;
			}
		}
		if (filter == null)
			filter = OpenFlFactory.createFilter(filterType);

		for (key in allParams.keys()) {
			var value1:Dynamic = params1 != null ? params1.get(key) : null;
			var value2:Dynamic = params2 != null ? params2.get(key) : null;
			if (value1 == null && value2 == null)
				throw "Filter parameter " + key + " is not set in both filters";
			if (value1 == null)
				value1 = getDefaultFilterValue(key, value2);
			if (value2 == null)
				value2 = getDefaultFilterValue(key, value1);

			var lerpValue = lerp(value1, value2, t, ease);
			trace(filterType, key, value1, "=>", value2, t, lerpValue);
			Reflect.setProperty(filter, key, lerpValue);
		}

		return filter;
	}

	public static function getDefaultFilterValue(key:String, defaultValue:Dynamic):Dynamic {
		switch (key) {
			case "blurX", "blurY", "strength", "distance":
				return 0;
			default:
				return defaultValue;
		}
	}

	public function resolveFrame(playheadIndex:Int):Int {
		var length = endFrame - startFrame + 1;
		if (length <= 0)
			return startFrame;

		switch (loop) {
			case LOOP:
				var i = playheadIndex % length;
				if (i < 0)
					i += length;
				return startFrame + i;

			case LOOP_REVERSE:
				var i = playheadIndex % length;
				if (i < 0)
					i += length;
				return endFrame - i;

			case PLAY_ONCE:
				var i = playheadIndex;
				if (i < 0)
					i = 0;
				if (i >= length)
					i = length - 1;
				return startFrame + i;

			case PLAY_ONCE_REVERSE:
				var i = playheadIndex;
				if (i < 0)
					i = 0;
				if (i >= length)
					i = length - 1;
				return endFrame - i;

			case SINGLE_FRAME:
				return startFrame;
		}
	}
}

class FrameDisplayObject {
	public var displayObject:DisplayObject;
	public var symbol:XFLSymbol;
	public var lastFrame:XFLFrame;
	public var element:XFLElement;
	public var used:Bool = false;
	public var depth:Int = -1;

	public function new(displayObject:DisplayObject, element:XFLElement) {
		this.displayObject = displayObject;
		this.element = element;
		if (element.type == SYMBOL_INSTANCE)
			this.symbol = cast(element, XFLSymbolInstance).symbol;
	}
}

class FrameLayerMask {
	public var layerMask:XFLLayer;
	public var movieClip:MovieClip;

	public function new(mc:MovieClip, layerMask:XFLLayer) {
		this.movieClip = mc;
		this.layerMask = layerMask;
	}
}
