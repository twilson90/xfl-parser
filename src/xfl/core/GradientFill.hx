package xfl.core;

import xfl.core.Types;

class GradientFill extends Fill {
	public var matrix:Matrix;
	public var gradientType:GradientType;
	public var spreadMethod:SpreadMethod;
	public var interpolationMethod:InterpolationMethod;
	public var entries:Array<GradientEntry>;

	public function new(matrix:Matrix = null, gradientType:GradientType = LINEAR, spreadMethod:SpreadMethod = PAD,
			interpolationMethod:InterpolationMethod = RGB, entries:Array<GradientEntry> = null) {
		super(GRADIENT);
		this.matrix = matrix != null ? matrix : new Matrix();
		this.gradientType = gradientType;
		this.spreadMethod = spreadMethod;
		this.interpolationMethod = interpolationMethod;
		this.entries = entries != null ? entries : [];
	}

	override public function copy():GradientFill {
		return new GradientFill(matrix.copy(), gradientType, spreadMethod, interpolationMethod, [for (e in entries) e.copy()]);
	}

	override public function fade(alpha:Float) {
		for (e in entries) {
			e.alpha *= alpha;
		}
	}

	public function sample(t:Float):{color:String, alpha:Float} {
		if (t <= entries[0].ratio)
			return {color: entries[0].color, alpha: entries[0].alpha};
		if (t >= entries[entries.length - 1].ratio)
			return {color: entries[entries.length - 1].color, alpha: entries[entries.length - 1].alpha};
		for (i in 0...entries.length - 1) {
			var a = entries[i];
			var b = entries[i + 1];
			if (t >= a.ratio && t <= b.ratio) {
				var local = (t - a.ratio) / (b.ratio - a.ratio);
				return {color: Utils.lerpColor(a.color, b.color, local), alpha: Utils.lerp(a.alpha, b.alpha, local)};
			}
		}
		return {color: entries[entries.length - 1].color, alpha: entries[entries.length - 1].alpha};
	}

	public function normalize(count:Int) {
		var newEntries:Array<GradientEntry> = [];
		for (i in 0...count) {
			var t = i / (count - 1);
			var s = sample(t);
			newEntries.push(new GradientEntry(s.color, s.alpha, t));
		}
		this.entries = newEntries;
		return this;
	}

	public function lerp(other:GradientFill, t:Float):GradientFill {
		if (entries.length > other.entries.length) {
			var count = Std.int(Math.max(entries.length, other.entries.length));
			other = other.copy().normalize(count);
		}
		if (other.entries.length > entries.length) {
			var count = Std.int(Math.max(entries.length, other.entries.length));
			normalize(count);
		}
		var newEntries:Array<GradientEntry> = [];
		for (i in 0...entries.length) {
			var entryA = entries[i];
			var entryB = other.entries[i];
			newEntries.push(new GradientEntry(Utils.lerpColor(entryA.color, entryB.color, t), Utils.lerp(entryA.alpha, entryB.alpha, t),
				Utils.lerp(entryA.ratio, entryB.ratio, t)));
		}
		return new GradientFill(matrix.copy().lerp(other.matrix, t), gradientType, spreadMethod, interpolationMethod, newEntries);
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			matrix: matrix,
			gradientType: gradientType,
			spreadMethod: spreadMethod,
			interpolationMethod: interpolationMethod,
			entries: entries,
		});
	}
}
