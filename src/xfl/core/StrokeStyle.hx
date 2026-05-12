package xfl.core;

import xfl.core.Types;

class StrokeStyle {
	public var type:StrokeType = SOLID;
	public var fillStyle:FillStyle = new FillStyle();
	public var scaleMode:LineScaleMode = NORMAL;
	public var caps:CapsStyle = ROUND;
	public var joints:JointsStyle = ROUND;
	public var weight:Float = 1.0;
	public var miterLimit:Float = 4.0;

	public function new() {}

	public function toJSON() {
		return {
			type: type,
			fillStyle: fillStyle,
			scaleMode: scaleMode,
			caps: caps,
			joints: joints,
			weight: weight,
			miterLimit: miterLimit,
		};
	}
}
