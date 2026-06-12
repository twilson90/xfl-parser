package xfl.core;

import xfl.core.Types;

class Layer extends Entity {
	public var name:String;
	public var index:Int = 0;
	public var frames:Array<Frame> = [];
	public var visible:Bool = true;
	public var duration:Int = 0;
	public var layerType:LayerType = NONE;
	public var parentLayerIndex:Int = -1;
	public var parentLayer(get, never):Layer;
	public var timeline(get, null):Timeline;
	public var children(get, never):Array<Layer>;

	private var _frameMap:Map<Int, Frame>;

	private inline function get_timeline():Timeline {
		return cast _parent;
	}

	public function get_children():Array<Layer> {
		var children:Array<Layer> = [];
		for (layer in timeline.layers) {
			if (layer.parentLayerIndex == index) {
				children.push(layer);
			}
		}
		return children;
	}

	public function get_parentLayer():Layer {
		return timeline.getLayer(parentLayerIndex);
	}

	public function getFrameAt(index:Int):Frame {
		if (_frameMap == null) {
			_frameMap = new Map<Int, Frame>();
			for (frame in frames) {
				for (i in 0...frame.duration) {
					_frameMap.set(frame.index + i, frame);
				}
			}
		}
		return _frameMap.get(index);
	}

	public inline function getFrameAt1(index1:Int):Frame {
		return getFrameAt(index1 - 1);
	}

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			index: index,
			name: name,
			frames: frames,
			visible: visible,
			duration: duration,
			layerType: layerType,
			parentLayerIndex: parentLayerIndex
		});
	}
}
