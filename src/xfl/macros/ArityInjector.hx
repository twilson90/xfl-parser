package xfl.macros;

import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;

class ArityInjector {
	public static macro function build():Array<Field> {
		// Get the current type being built (the enum)
		var fields = Context.getBuildFields();
		var type = Context.getLocalType();

		var enumType = switch type {
			case TEnum(e, _): e.get();
			default: Context.error("This macro can only be used on enums", Context.currentPos());
		}

		// Compute arities
		var arities = [
			for (c in enumType.constructs)
				switch c.type {
					case TFun(args, _):
						args.length;
					case _:
						0;
				}
		];

		// Create a static field 'arities' of type Array<Int>
		var aritiesField:Field = {
			name: "arities",
			access: [APublic, AStatic],
			kind: FVar(macro :Array<Int>, macro $v{arities}),
			pos: Context.currentPos()
		};

		fields.push(aritiesField);
		return fields;
	}
}
