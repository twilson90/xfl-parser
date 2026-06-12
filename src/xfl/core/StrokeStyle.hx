package xfl.core;

import xfl.core.Types;

class StrokeStyle extends Style {
	public var type:StrokeType;
	public var fillStyle:FillStyle;
	public var scaleMode:LineScaleMode;
	public var caps:CapsStyle;
	public var joints:JointsStyle;
	public var weight:Float;
	public var miterLimit:Float;

	public function new(type:StrokeType = SOLID, fillStyle:FillStyle = null, scaleMode:LineScaleMode = NORMAL, caps:CapsStyle = ROUND,
			joints:JointsStyle = ROUND, weight:Float = 1.0, miterLimit:Float = 4.0) {
		this.type = type;
		this.fillStyle = fillStyle != null ? fillStyle : new FillStyle();
		this.scaleMode = scaleMode;
		this.caps = caps;
		this.joints = joints;
		this.weight = weight;
		this.miterLimit = miterLimit;
	}

	public function copy() {
		return new StrokeStyle(type, fillStyle.copy(), scaleMode, caps, joints, weight, miterLimit);
	}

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
