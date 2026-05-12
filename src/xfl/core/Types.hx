package xfl.core;

enum TextFieldType {
	STATIC;
	DYNAMIC;
	INPUT;
}

enum TextAlignment {
	LEFT;
	CENTER;
	RIGHT;
}

enum TweenType {
	NONE;
	CLASSIC;
	MOTION;
}

enum FilterType {
	BLUR;
	DROP_SHADOW;
	GLOW;
	BEVEL;
	GRADIENT_GLOW;
	GRADIENT_BEVEL;
	ADJUST_COLOR;
	UNKNOWN;
}

enum EdgeType {
	LINE(x0:Float, y0:Float, x1:Float, y1:Float);
	CURVE(x0:Float, y0:Float, x1:Float, y1:Float, x2:Float, y2:Float);
}

enum ElementType {
	SHAPE;
	GROUP;
	SYMBOL_INSTANCE;
	BITMAP_INSTANCE;
	TEXT_FIELD;
	UNKNOWN;
}

enum SymbolType {
	MOVIE_CLIP;
	GRAPHIC;
	BUTTON;
}

enum SymbolLoop {
	LOOP;
	PLAY_ONCE;
	SINGLE_FRAME;
	PLAY_ONCE_REVERSE;
	LOOP_REVERSE;
}

enum StrokeType {
	SOLID;
	DASHED;
	HATCHED;
	STIPPLE;
	RAGGED;
	DOTTED;
}

enum LineScaleMode {
	NONE;
	NORMAL;
	HORIZONTAL;
	VERTICAL;
}

enum JointsStyle {
	MITER;
	ROUND;
	BEVEL;
}

enum CapsStyle {
	NONE;
	ROUND;
	SQUARE;
}

enum FillType {
	SOLID;
	GRADIENT;
	BITMAP;
	UNKNOWN;
}

enum GradientType {
	LINEAR;
	RADIAL;
}

enum SpreadMethod {
	PAD;
	REFLECT;
	REPEAT;
}

enum InterpolationMethod {
	RGB;
	LINEAR_RGB;
}

enum MediaType {
	SOUND;
	BITMAP;
	UNKNOWN;
}

enum LayerType {
	NONE;
	FOLDER;
	MASK;
}

enum BlendMode {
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

enum TweenRotation {
	NONE;
	AUTO;
	CLOCKWISE;
	COUNTER_CLOCKWISE;
}

enum EaseTarget {
	POSITION;
	SCALE;
	ROTATION;
	COLORS;
	FILTERS;
	ALL;
}
