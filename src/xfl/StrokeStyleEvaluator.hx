package xfl;

import xfl.XFLDocument;

private typedef Point = {x:Float, y:Float};
private typedef StrokeNode = {s:Float, x:Float, y:Float, tx:Float, ty:Float};

private interface StrokePattern {
	function getNextVisibilityBoundary(s:Float):Float;
	function isVisible(s:Float):Bool;
	function getOffset(s:Float):Float;
	function getSampleInterval():Float;
}

private class DashedPattern implements StrokePattern {
	var length:Float;
	var spacing:Float;
	var cycle:Float;

	public function new(length:Float, spacing:Float) {
		this.length = length;
		this.spacing = spacing;
		this.cycle = length + spacing;
	}

	public function getNextVisibilityBoundary(s:Float):Float {
		var eps = 0.0001;
		var mod = s % cycle;

		if (length == 0) {
			if (mod < eps)
				return s;
			return s + (cycle - mod);
		}

		if (mod < length) {
			return s + (length - mod);
		} else {
			return s + (cycle - mod);
		}
	}

	public function isVisible(s:Float):Bool {
		if (length == 0) {
			var mod = s % cycle;
			return mod < 0.01 || mod > cycle - 0.01;
		}
		return (s % cycle) < length;
	}

	public function getOffset(s:Float):Float
		return 0.0;

	public function getSampleInterval():Float
		return 2.0;
}

private class RaggedPattern implements StrokePattern {
	var pattern:XFLRaggedPattern;
	var waveHeight:XFLRaggedWaveHeight;
	var waveLength:XFLRaggedWaveLength;

	var amplitude:Float;
	var waveStep:Float;

	var onLen:Float;
	var offLen:Float;
	var cycle:Float;

	public function new(pattern:XFLRaggedPattern, waveHeight:XFLRaggedWaveHeight, waveLength:XFLRaggedWaveLength, weight:Float) {
		this.pattern = pattern;
		this.waveHeight = waveHeight;
		this.waveLength = waveLength;

		amplitude = switch (waveHeight) {
			case FLAT: 0.0;
			case WAVY: 1.0 * Math.max(weight, 1.0);
			case VERY_WAVY: 2.0 * Math.max(weight, 1.0);
			case WILD: 4.0 * Math.max(weight, 1.0);
			default: 0.0;
		};

		waveStep = switch (waveLength) {
			case VERY_SHORT: 15.0;
			case SHORT: 30.0;
			case MEDIUM: 60.0;
			case LONG: 120.0;
			default: 30.0;
		};

		onLen = waveStep;
		offLen = waveStep * 0.3;
		cycle = onLen + offLen;
	}

	public function getNextVisibilityBoundary(s:Float):Float {
		if (pattern == SOLID || pattern == TRIPLE_DOTTED || pattern == RANDOM_TRIPLE_DOTTED) {
			return Math.POSITIVE_INFINITY;
		}
		if (pattern == RANDOM || pattern == RANDOM_DOTTED) {
			return (Math.floor(s / waveStep) + 1) * waveStep;
		}

		var nextOn = Math.ceil(s / cycle) * cycle;
		var nextOff = Math.ceil((s - onLen) / cycle) * cycle + onLen;
		var eps = 0.0001;
		if (nextOn <= s + eps)
			nextOn += cycle;
		if (nextOff <= s + eps)
			nextOff += cycle;
		return Math.min(nextOn, nextOff);
	}

	public function isVisible(s:Float):Bool {
		return switch (pattern) {
			case SOLID: true;
			case SIMPLE, DOTTED: (s % cycle) < onLen;
			case RANDOM, RANDOM_DOTTED: hash01(Math.floor(s / waveStep)) > 0.2;
			case TRIPLE_DOTTED, RANDOM_TRIPLE_DOTTED: true;
			default: true;
		}
	}

	public function getOffset(s:Float):Float {
		if (amplitude == 0.0)
			return 0.0;
		var freq = 1.0 / waveStep;
		var n = _valueNoise(s * freq);
		var disp = (n * 2 - 1) * amplitude;

		if (waveHeight == WILD) {
			var n2 = _valueNoise(s * freq * 4.0 + 13.37);
			disp += (n2 * 2 - 1) * (amplitude * 0.5);
		}
		return disp;
	}

	public function getSampleInterval():Float {
		return waveStep;
	}

	static inline function hash01(k:Int):Float {
		var x = k * 0x2545F491;
		x = ((x >>> 16) ^ x) * 0x45d9f3b;
		x = ((x >>> 16) ^ x) * 0x45d9f3b;
		x = (x >>> 16) ^ x;
		return (x & 0x7FFFFFFF) / 0x80000000;
	}

	static function _valueNoise(x:Float):Float {
		var i = Math.floor(x);
		var f = x - i;
		var u = f * f * (3 - 2 * f);
		return hash01(Std.int(i)) * (1 - u) + hash01(Std.int(i) + 1) * u;
	}
}

// ============================================================================
// Geometry — Evaluates the original curve directly without flattening
// ============================================================================

private typedef SegmentData = {
	seg:XFLSegment,
	startS:Float,
	endS:Float,
	len:Float
};

class ContourWalker {
	var segments:Array<SegmentData>;

	public var totalLen:Float;

	public function new(segments:Array<XFLSegment>) {
		this.segments = [];
		var s = 0.0;
		for (seg in segments) {
			var len = _calcLength(seg);
			if (len < 0.0001)
				continue;
			this.segments.push({
				seg: seg,
				startS: s,
				endS: s + len,
				len: len
			});
			s += len;
		}
		totalLen = s;
	}

	function _calcLength(seg:XFLSegment):Float {
		switch (seg) {
			case LINE(x0, y0, x1, y1):
				var dx = x1 - x0;
				var dy = y1 - y0;
				return Math.sqrt(dx * dx + dy * dy);
			case CURVE(x0, y0, cx, cy, x1, y1):
				var len = 0.0;
				var prevX = x0;
				var prevY = y0;
				var N = 10;
				for (i in 1...(N + 1)) {
					var t = i / N;
					var mt = 1 - t;
					var x = mt * mt * x0 + 2 * mt * t * cx + t * t * x1;
					var y = mt * mt * y0 + 2 * mt * t * cy + t * t * y1;
					var dx = x - prevX;
					var dy = y - prevY;
					len += Math.sqrt(dx * dx + dy * dy);
					prevX = x;
					prevY = y;
				}
				return len;
		}
	}

	public function getPointAndTangent(s:Float):{
		x:Float,
		y:Float,
		tx:Float,
		ty:Float
	} {
		if (s < 0)
			s = 0;
		if (s > totalLen)
			s = totalLen;

		var lo = 0, hi = segments.length - 1;
		while (lo < hi) {
			var mid = (lo + hi + 1) >> 1;
			if (segments[mid].startS <= s)
				lo = mid;
			else
				hi = mid - 1;
		}

		var data = segments[lo];
		var localS = s - data.startS;
		var t = data.len > 0.0001 ? localS / data.len : 0.0;

		switch (data.seg) {
			case LINE(x0, y0, x1, y1):
				var x = x0 + (x1 - x0) * t;
				var y = y0 + (y1 - y0) * t;
				var dx = x1 - x0;
				var dy = y1 - y0;
				var len = Math.sqrt(dx * dx + dy * dy);
				var tx = len > 0.0001 ? dx / len : 1.0;
				var ty = len > 0.0001 ? dy / len : 0.0;
				return {
					x: x,
					y: y,
					tx: tx,
					ty: ty
				};
			case CURVE(x0, y0, cx, cy, x1, y1):
				var mt = 1 - t;
				var x = mt * mt * x0 + 2 * mt * t * cx + t * t * x1;
				var y = mt * mt * y0 + 2 * mt * t * cy + t * t * y1;
				var dx = 2 * mt * (cx - x0) + 2 * t * (x1 - cx);
				var dy = 2 * mt * (cy - y0) + 2 * t * (y1 - cy);
				var len = Math.sqrt(dx * dx + dy * dy);
				var tx = len > 0.0001 ? dx / len : 1.0;
				var ty = len > 0.0001 ? dy / len : 0.0;
				return {
					x: x,
					y: y,
					tx: tx,
					ty: ty
				};
		}
	}
}

class ArclengthWalker {
	public static function apply(walker:ContourWalker, pattern:StrokePattern):Array<XFLSegment> {
		var totalLen = walker.totalLen;
		if (totalLen < 0.0001)
			return [];

		var samples:Array<Float> = [0.0];
		var s = 0.0;
		var sampleInterval = pattern.getSampleInterval();
		var eps = 0.0001;

		while (s < totalLen - eps) {
			var nextSample = s + sampleInterval;
			var nextBoundary = pattern.getNextVisibilityBoundary(s);
			var next = Math.min(totalLen, Math.min(nextSample, nextBoundary));
			samples.push(next);

			if (nextBoundary <= s + eps) {
				s += eps;
			} else {
				s = next;
			}
		}

		if (pattern.getNextVisibilityBoundary(totalLen) == totalLen) {
			samples.push(totalLen);
		}

		var nodes:Array<StrokeNode> = [];
		for (i in 0...samples.length) {
			var s = samples[i];
			var pt = walker.getPointAndTangent(s);

			var offset = 0.0;
			if (i > 0 && i < samples.length - 1) {
				offset = pattern.getOffset(s);
			}

			nodes.push({
				s: s,
				x: pt.x - pt.ty * offset,
				y: pt.y + pt.tx * offset,
				tx: pt.tx,
				ty: pt.ty
			});
		}

		var result:Array<XFLSegment> = [];
		for (i in 1...nodes.length) {
			var a = nodes[i - 1];
			var b = nodes[i];
			var midS = (a.s + b.s) * 0.5;

			if (pattern.isVisible(midS)) {
				var dist = Math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));

				// If there's no displacement, use a straight LINE.
				// This also cleanly handles zero-length dots (dist < 0.001).
				if (dist < 0.001 || pattern.getOffset(midS) == 0.0) {
					result.push(LINE(a.x, a.y, b.x, b.y));
				} else {
					// Calculate the exact midpoint on the displaced curve
					var pt = walker.getPointAndTangent(midS);
					var offset = pattern.getOffset(midS);
					var mx = pt.x - pt.ty * offset;
					var my = pt.y + pt.tx * offset;

					// Control point C = 2*M - 0.5*A - 0.5*B (Perfect quadratic Bezier fit)
					var cpX = 2 * mx - 0.5 * a.x - 0.5 * b.x;
					var cpY = 2 * my - 0.5 * a.y - 0.5 * b.y;

					result.push(CURVE(a.x, a.y, cpX, cpY, b.x, b.y));
				}
			}
		}

		return result;
	}
}

class StrokeStyleEvaluator {
	public static function evaluate(segments:Array<XFLSegment>, type:XFLStrokeType, weight:Float = 1.0):Array<XFLSegment> {
		var pattern:StrokePattern = null;
		if (type != null) {
			switch (type) {
				case DASHED(length, spacing):
					pattern = new DashedPattern(length, spacing);
				case DOTTED(dotSpace):
					pattern = new DashedPattern(0.0, dotSpace);
				case RAGGED(pat, wh, wl):
					pattern = new RaggedPattern(pat, wh, wl, weight);
				// case HATCHED(th, sp, ji, r, c, l):
				// 	pattern = new HatchedPattern(th, sp, ji, r, c, l, weight);
				// case STIPPLE(d, v, den):
				// 	pattern = new StipplePattern(d, v, den, weight);
				default:
			};
		}

		if (pattern == null)
			return segments;

		var walker = new ContourWalker(segments);
		return ArclengthWalker.apply(walker, pattern);
	}
}
