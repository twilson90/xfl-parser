package xfl.core;

import xfl.core.Types;
import haxe.io.Path;

class Symbol extends Entity {
	public var href:String;
	public var name:String;
	public var timeline:Timeline;
	public var scale9Grid:Rectangle;
	public var path(get, never):String;

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			name: name,
			href: href,
			timeline: timeline,
			scale9Grid: scale9Grid,
		});
	}

	public function get_path():String {
		return Path.join([document.dir, href]);
	}
}
