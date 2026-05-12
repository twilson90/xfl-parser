package xfl.macros;

import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;

class ArityBuilder {
	public static macro function getAritiesByName(enumName:String):Expr {
		var t = Context.getType(enumName);
		var enumType = switch t {
			case TEnum(e, _): e.get();
			case _: Context.error('Not an enum: $enumName', Context.currentPos());
		}
		var arities = [];
		for (ctor in enumType.constructs) {
			var count = switch ctor.type {
				case TFun(args, _): args.length;
				case _: 0;
			}
			arities.push(count);
		}
		return macro $v{arities};
	}
}
