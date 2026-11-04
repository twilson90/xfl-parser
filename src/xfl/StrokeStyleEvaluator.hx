package xfl;

import xfl.XFLDocument;

private typedef Span = {a:Float, b:Float};

// ============================================================================
// Tuning — everything you'd want to tweak to match Flash lives here
// ============================================================================

private class Tuning {
	// ---- output density ----

	/** Quadratic pieces per wave keyframe (half oscillation). 2 = old behaviour, 1 = half the segments. */
	public static inline var PRECISION = 2.0;

	/** Max piece length where there is no wave (only matters on curved bases). */
	public static inline var FLAT_STEP = 64.0;

	/** A piece whose midpoint is within this squared distance of its chord becomes a LINE. */
	public static inline var FLAT_TOL_SQ = 1e-6;

	/** Each keyframe's height is amp * (KEY_MIN..1). Raise for more uniform waves, lower for more variety. */
	public static inline var KEY_MIN = 0.0;

	public static inline function waveAmplitude(h:XFLRaggedWaveHeight):Float
		return switch (h) {
			case WAVY: 0.25;
			case VERY_WAVY: 0.5;
			case WILD: 0.75;
			default: 0.0;
		};

	// ---- wave length: full oscillation period (x weight) ----
	public static inline function wavePeriod(l:XFLRaggedWaveLength):Float
		return 2 * switch (l) {
			case VERY_SHORT: 1;
			case SHORT: 2;
			case MEDIUM: 3;
			case LONG: 4;
			default: 2;
		};

	/** Random +/- variation of the wave period per contour (0 = none). */
	public static inline var PERIOD_JITTER = 0.0;

	// ---- breaks ----

	/** Median span before a break (x weight). 15 -> 300 at w=20 SHORT. */
	public static inline function spanMedian(l:XFLRaggedWaveLength):Float
		return switch (l) {
			case VERY_SHORT: 7.5;
			case SHORT: 15.0;
			case MEDIUM: 30.0;
			case LONG: 60.0;
			default: 15.0;
		};

	/** Span = median * (1 +/- jitter). 1/3 -> 200..400 around a 300 median. */
	public static inline var SPAN_JITTER = 1.0 / 3.0;

	public static inline var SPAN_JITTER_RANDOM = 0.6;

	/** Gap length (x weight). Keep above 1.0 or round caps will close it. */
	public static inline var GAP = 1.05;

	/** Leftover after the last gap shorter than this fraction of the median is merged into the last span. */
	public static inline var STUB_FRACTION = 0.25;

	/** Wave fades to zero over this distance at each span end (x weight). 0 = no taper. */
	public static inline var TAPER = 1.5;

	// ---- misc ----
	public static inline var MIN_WEIGHT = 0.1;
	public static inline var MIN_DASH = 0.01;
}

// ============================================================================
// Noise / Rng — deterministic, stateless hash noise
// ============================================================================

private class Noise {
	public static inline function hash(k:Int):Int {
		var x = k * 0x45D9F3B;
		x = ((x >>> 16) ^ x) * 0x45D9F3B;
		x = ((x >>> 16) ^ x) * 0x45D9F3B;
		return (x >>> 16) ^ x;
	}

	/** [0, 1). Note the Float literal: 0x80000000 as an Int is NEGATIVE in Haxe. */
	public static inline function unit(k:Int):Float
		return (hash(k) & 0x7FFFFFFF) / 2147483648.0;
}

private class Rng {
	var state:Int;

	public function new(seed:Int)
		state = seed;

	public function next():Float {
		state += -1640531527; // 0x9E3779B9
		return Noise.unit(state);
	}

	public function nextInt():Int {
		state += -1640531527;
		return Noise.hash(state);
	}
}

// ============================================================================
// Style — every tunable number lives here
// ============================================================================

private class Style {
	public var gap = 0.0; // 0 = unbroken
	public var spanMedian = 0.0;
	public var spanJitter = 0.0;
	public var amplitude = 0.0;
	public var keySpacing = 1.0;
	public var wild = false;
	public var taper = 0.0;
	public var step = Tuning.FLAT_STEP;

	public function new() {}

	public static function dashed(len:Float, gap:Float):Style {
		var s = new Style();
		s.spanMedian = Math.max(len, Tuning.MIN_DASH);
		s.gap = gap;
		return s;
	}

	public static function ragged(pattern:XFLRaggedPattern, height:XFLRaggedWaveHeight, length:XFLRaggedWaveLength, weight:Float, rng:Rng):Style {
		var w = Math.max(weight, Tuning.MIN_WEIGHT);
		var s = new Style();

		s.amplitude = w * Tuning.waveAmplitude(height);
		s.wild = height == WILD;

		var period = w * Tuning.wavePeriod(length) * (1.0 + Tuning.PERIOD_JITTER * (rng.next() * 2 - 1));
		s.keySpacing = Math.max(period * 0.5, 0.5);
		s.taper = w * Tuning.TAPER;

		if (s.amplitude > 0) {
			s.step = s.keySpacing / Tuning.PRECISION;
		}

		s.spanMedian = w * Tuning.spanMedian(length);
		s.spanJitter = Tuning.SPAN_JITTER;
		s.gap = w * Tuning.GAP;

		switch (pattern) {
			case SOLID:
				s.gap = 0.0;
			case RANDOM, RANDOM_DOTTED:
				s.spanJitter = Tuning.SPAN_JITTER_RANDOM;
			default:
		}
		return s;
	}

	public function layout(length:Float, rng:Rng):Array<Span> {
		if (gap <= 0)
			return [{a: 0.0, b: length}];

		var out:Array<Span> = [];
		var s = 0.0;
		while (s < length - StrokeStyleEvaluator.EPSILON) {
			var len = Math.max(Tuning.MIN_DASH, spanMedian * (1.0 + spanJitter * (rng.next() * 2 - 1)));
			var b = s + len;
			if (spanJitter > 0 && length - (b + gap) < spanMedian * Tuning.STUB_FRACTION)
				b = length;
			b = Math.min(b, length);
			out.push({a: s, b: b});
			s = b + gap;
		}
		return out;
	}
}

// ============================================================================
// Wave — smooth, zero-mean displacement as a function of arclength
// ============================================================================

private class Wave {
	var amp:Float;
	var spacing:Float;
	var phase:Float;
	var seed:Int;
	var wild:Bool;

	public function new(style:Style, rng:Rng) {
		amp = style.amplitude;
		spacing = style.keySpacing;
		wild = style.wild;
		seed = rng.nextInt();
		phase = rng.next() * spacing;
	}

	public function at(s:Float):Float {
		if (amp == 0.0)
			return 0.0;
		var x = s + phase;
		var v = _octave(x, spacing, amp, seed, true);
		return v;
	}

	/** Cosine-interpolated random keyframes. */
	static function _octave(x:Float, spacing:Float, amp:Float, seed:Int, alternate:Bool):Float {
		var u = x / spacing;
		var k = Math.floor(u);
		var t = 0.5 - 0.5 * Math.cos(Math.PI * (u - k));
		var v0 = _key(k, amp, seed, alternate);
		var v1 = _key(k + 1, amp, seed, alternate);
		return v0 + (v1 - v0) * t;
	}

	/** Alternating sign guarantees the wave crosses the baseline every keyframe. */
	static inline function _key(k:Int, amp:Float, seed:Int, alternate:Bool):Float {
		var r = Noise.unit(seed + k * 0x1B873593);
		return alternate ? ((k & 1) == 0 ? 1.0 : -1.0) * amp * (Tuning.KEY_MIN + (1.0 - Tuning.KEY_MIN) * r) : amp * (r * 2 - 1);
	}
}

// ============================================================================
// ArcLengthCurve — a polycurve parametrized by true arclength
// ============================================================================

private class Frame {
	public var x = 0.0;
	public var y = 0.0;
	public var tx = 1.0; // unit tangent
	public var ty = 0.0;

	public function new() {}
}

private class Piece {
	public var seg:XFLSegment;
	public var start:Float;
	public var len:Float;
	public var lut:Array<Float>; // cumulative length at t = i/N (curves only)

	public function new(seg:XFLSegment, start:Float, len:Float, lut:Array<Float>) {
		this.seg = seg;
		this.start = start;
		this.len = len;
		this.lut = lut;
	}
}

private class ArcLengthCurve {
	static inline var N = 16;

	var pieces:Array<Piece> = [];

	public var length(default, null):Float;

	public function new(input:Array<XFLSegment>) {
		var s = 0.0;
		for (seg in input) {
			var lut:Array<Float> = null;
			var len:Float;
			switch (seg) {
				case LINE(x0, y0, x1, y1):
					var dx = x1 - x0, dy = y1 - y0;
					len = Math.sqrt(dx * dx + dy * dy);
				case CURVE(x0, y0, cx, cy, x1, y1):
					lut = [0.0];
					var px = x0, py = y0;
					for (i in 1...N + 1) {
						var t = i / N, mt = 1 - t;
						var x = mt * mt * x0 + 2 * mt * t * cx + t * t * x1;
						var y = mt * mt * y0 + 2 * mt * t * cy + t * t * y1;
						var dx = x - px, dy = y - py;
						lut.push(lut[i - 1] + Math.sqrt(dx * dx + dy * dy));
						px = x;
						py = y;
					}
					len = lut[N];
			}
			if (len < StrokeStyleEvaluator.EPSILON)
				continue;
			pieces.push(new Piece(seg, s, len, lut));
			s += len;
		}
		length = s;
	}

	function _pieceAt(s:Float):Piece {
		var lo = 0, hi = pieces.length - 1;
		while (lo < hi) {
			var mid = (lo + hi + 1) >> 1;
			if (pieces[mid].start <= s)
				lo = mid;
			else
				hi = mid - 1;
		}
		return pieces[lo];
	}

	/** End of the base segment containing s: pieces shouldn't straddle joins. */
	public function nextJoin(s:Float):Float {
		var p = _pieceAt(s);
		return p.start + p.len;
	}

	public function at(s:Float, out:Frame):Void {
		s = Math.max(0.0, Math.min(s, length));
		var p = _pieceAt(s);
		var local = s - p.start;

		switch (p.seg) {
			case LINE(x0, y0, x1, y1):
				var t = local / p.len;
				out.x = x0 + (x1 - x0) * t;
				out.y = y0 + (y1 - y0) * t;
				out.tx = (x1 - x0) / p.len;
				out.ty = (y1 - y0) / p.len;

			case CURVE(x0, y0, cx, cy, x1, y1):
				var t = _tAt(p.lut, local);
				var mt = 1 - t;
				out.x = mt * mt * x0 + 2 * mt * t * cx + t * t * x1;
				out.y = mt * mt * y0 + 2 * mt * t * cy + t * t * y1;
				var dx = 2 * mt * (cx - x0) + 2 * t * (x1 - cx);
				var dy = 2 * mt * (cy - y0) + 2 * t * (y1 - cy);
				var d = Math.sqrt(dx * dx + dy * dy);
				if (d > StrokeStyleEvaluator.EPSILON) {
					out.tx = dx / d;
					out.ty = dy / d;
				} else {
					out.tx = 1.0;
					out.ty = 0.0;
				}
		}
	}

	/** Invert the length table: distance along the segment -> bezier t. */
	static function _tAt(lut:Array<Float>, local:Float):Float {
		var lo = 0, hi = N - 1;
		while (lo < hi) {
			var mid = (lo + hi + 1) >> 1;
			if (lut[mid] <= local)
				lo = mid;
			else
				hi = mid - 1;
		}
		var span = lut[lo + 1] - lut[lo];
		var f = span > 0 ? (local - lut[lo]) / span : 0.0;
		return (lo + Math.min(f, 1.0)) / N;
	}
}

// ============================================================================
// StrokeStyleEvaluator — split, layout, emit
// ============================================================================

class StrokeStyleEvaluator {
	public static inline var EPSILON = 0.0001;

	/** Gap between segments larger than this = new contour. */
	static inline var JOIN_EPSILON = 0.001;

	/** Pass a seed for repeatable output; omit for a fresh random look. */
	public static function evaluate(segments:Array<XFLSegment>, type:XFLStrokeType, weight:Float = 1.0, seed:Null<Int> = null):Array<XFLSegment> {
		var rng = new Rng(seed != null ? seed : Std.random(0x7FFFFFFF));
		var style = _createStyle(type, weight, rng);
		if (style == null)
			return segments;

		var out:Array<XFLSegment> = [];
		for (contour in _splitAtGaps(segments)) {
			var curve = new ArcLengthCurve(contour);
			if (curve.length < EPSILON)
				continue;
			var wave = new Wave(style, rng);
			for (span in style.layout(curve.length, rng))
				_emitSpan(curve, wave, style, span.a, span.b, out);
		}
		return out;
	}

	static function _createStyle(type:XFLStrokeType, weight:Float, rng:Rng):Style {
		if (type == null)
			return null;
		return switch (type) {
			case DASHED(len, gap): Style.dashed(len, gap);
			case DOTTED(gap): Style.dashed(0.0, gap);
			case RAGGED(p, wh, wl): Style.ragged(p, wh, wl, weight, rng);
			default: null;
		};
	}

	// ---- emit one visible span as a chain of quadratic beziers ----

	static function _emitSpan(curve:ArcLengthCurve, wave:Wave, style:Style, a:Float, b:Float, out:Array<XFLSegment>):Void {
		var taper = Math.min(style.taper, (b - a) * 0.5);
		var fA = new Frame(), fB = new Frame(), fM = new Frame();

		var s0 = a;
		_sample(curve, wave, a, b, taper, s0, fA);

		while (s0 < b - EPSILON) {
			var s1 = Math.min(Math.min(s0 + style.step, b), curve.nextJoin(s0));
			_sample(curve, wave, a, b, taper, s1, fB);
			_sample(curve, wave, a, b, taper, (s0 + s1) * 0.5, fM);

			var mx = (fA.x + fB.x) * 0.5, my = (fA.y + fB.y) * 0.5;
			var dx = fM.x - mx, dy = fM.y - my;
			out.push(dx * dx + dy * dy < Tuning.FLAT_TOL_SQ ? LINE(fA.x, fA.y, fB.x, fB.y) : CURVE(fA.x, fA.y, 2 * fM.x - mx, 2 * fM.y - my, fB.x, fB.y));

			var t = fA;
			fA = fB;
			fB = t;
			s0 = s1;
		}
	}

	/** Point on the curve at s, pushed sideways by the (tapered) wave. */
	static inline function _sample(curve:ArcLengthCurve, wave:Wave, a:Float, b:Float, taper:Float, s:Float, out:Frame):Void {
		curve.at(s, out);
		var off = wave.at(s) * _envelope(Math.min(s - a, b - s), taper);
		out.x -= out.ty * off;
		out.y += out.tx * off;
	}

	static inline function _envelope(distFromEnd:Float, taper:Float):Float {
		if (taper <= 0)
			return 1.0;
		var d = Math.max(0.0, Math.min(distFromEnd / taper, 1.0));
		return d * d * (3 - 2 * d);
	}

	// ---- split into contours ----

	static function _splitAtGaps(segments:Array<XFLSegment>):Array<Array<XFLSegment>> {
		var runs:Array<Array<XFLSegment>> = [];
		var run:Array<XFLSegment> = [];
		var px = 0.0, py = 0.0, hasPrev = false;

		for (seg in segments) {
			var sx:Float, sy:Float, ex:Float, ey:Float;
			switch (seg) {
				case LINE(x0, y0, x1, y1):
					sx = x0;
					sy = y0;
					ex = x1;
					ey = y1;
				case CURVE(x0, y0, _, _, x1, y1):
					sx = x0;
					sy = y0;
					ex = x1;
					ey = y1;
			}
			var dx = px - sx, dy = py - sy;
			if (hasPrev && dx * dx + dy * dy > JOIN_EPSILON * JOIN_EPSILON) {
				runs.push(run);
				run = [];
			}
			run.push(seg);
			px = ex;
			py = ey;
			hasPrev = true;
		}
		if (run.length > 0)
			runs.push(run);
		return runs;
	}
}
