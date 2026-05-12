package xfl.core;

import xfl.core.Types;

class TextFormat {
	public var size:Float = 12.0;
	public var alignment:TextAlignment = LEFT;
	public var indent:Float = 0.0;
	public var leftMargin:Float = 0.0;
	public var rightMargin:Float = 0.0;
	public var letterSpacing:Null<Float> = null;
	public var lineSpacing:Null<Float> = null;
	public var lineHeight:Null<Float> = null;
	public var font:String = "ArialMT";
	public var color:String = "#000000";
	public var kerning:Bool = true;
	public var beginIndex:Int = -1;
	public var endIndex:Int = -1;

	public function new() {}
}
