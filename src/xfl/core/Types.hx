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
	CLASSIC;
	MOTION;
	SHAPE;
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

enum Segment {
	LINE(x0:Float, y0:Float, x1:Float, y1:Float);
	CURVE(x0:Float, y0:Float, x1:Float, y1:Float, x2:Float, y2:Float);
}

enum ElementType {
	SHAPE;
	GROUP;
	SYMBOL_INSTANCE;
	BITMAP_INSTANCE;
	TEXT_FIELD;
	// MORPH_SHAPE;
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

enum EaseType {
	CLASSIC;
	CUSTOM;
	QUAD_IN;
	QUAD_OUT;
	QUAD_IN_OUT;
	CUBIC_IN;
	CUBIC_OUT;
	CUBIC_IN_OUT;
	QUART_IN;
	QUART_OUT;
	QUART_IN_OUT;
	QUINT_IN;
	QUINT_OUT;
	QUINT_IN_OUT;
	SINE_IN;
	SINE_OUT;
	SINE_IN_OUT;
	BACK_IN;
	BACK_OUT;
	BACK_IN_OUT;
	CIRC_IN;
	CIRC_OUT;
	CIRC_IN_OUT;
	BOUNCE_IN;
	BOUNCE_OUT;
	BOUNCE_IN_OUT;
	ELASTIC_IN;
	ELASTIC_OUT;
	ELASTIC_IN_OUT;
}
