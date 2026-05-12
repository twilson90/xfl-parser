package xfl.core;

import xfl.core.Types;

class TextField extends Element {
	public var selectable:Bool = false;
	public var textFieldType:TextFieldType = DYNAMIC;
	public var width:Float = 0.0;
	public var height:Float = 0.0;
	public var wrap:Bool = false;
	public var password:Bool = false;
	public var multiline:Bool = false;
	public var text:String = "";
	public var textFormats:Array<TextFormat> = [];
	public var defaultTextFormat(get, never):Null<TextFormat>;

	public function new(parent:Entity) {
		super(TEXT_FIELD, parent);
	}

	public inline function get_defaultTextFormat():TextFormat {
		return textFormats[textFormats.length - 1];
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			selectable: selectable,
			textFieldType: textFieldType,
			width: width,
			height: height,
			wrap: wrap,
			password: password,
			multiline: multiline,
			text: text,
			textFormats: textFormats,
		});
	}
}
