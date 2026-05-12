package xfl.macros;

import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.ComplexTypeTools;

class EntityMacro {
	public static macro function build():Array<Field> {
		var fields = Context.getBuildFields();

		// Build the object expression with type information
		var objFields:Array<ObjectField> = [];

		for (f in fields) {
			switch (f.kind) {
				case FVar(t, _) | FProp(_, _, t, _):
					if (t != null) {
						var typeInfo = complexTypeToTypeInfo(t, Context.currentPos());
						objFields.push({
							field: f.name,
							expr: macro {
								type: $v{typeInfo.type},
								elementType: $v{typeInfo.elementType}
							}
						});
					}
				default:
			}
		}

		// Create the object literal
		var typeMapExpr = {expr: EObjectDecl(objFields), pos: Context.currentPos()};

		// Add the static field
		fields.push({
			name: "__fieldTypes",
			access: [APublic, AStatic],
			kind: FVar(macro :Dynamic, typeMapExpr),
			pos: Context.currentPos()
		});

		return fields;
	}

	// Convert ComplexType to structured type information
	static function complexTypeToTypeInfo(t:ComplexType, pos:Position):{
		type:String,
		?elementType:String
	} {
		switch (t) {
			case TPath(p):
				var ct = ComplexTypeTools.toType(t);

				return switch (ct) {
					case TInst(c, _):
						{
							type: c.get().pack.concat([c.get().name]).join("."),
							elementType: null
						}
					case TAbstract(a, _):
						{
							type: a.get().pack.concat([a.get().name]).join("."),
							elementType: null
						}
					case TEnum(e, _):
						{
							type: e.get().pack.concat([e.get().name]).join("."),
							elementType: null
						}
					default:
						{
							type: p.name, // fallback
							elementType: null
						}
				}
			case TFunction(args, ret):
				return {type: "Function", elementType: null};
			case TAnonymous(fields):
				return {type: "{}", elementType: null};
			case TParent(t):
				return complexTypeToTypeInfo(t, pos);
			default:
				return {type: "Unknown", elementType: null};
		}
	}

	static function paramToString(p:TypeParam):String {
		switch (p) {
			case TPType(t):
				return complexTypeToTypeString(t);
			case TPExpr(e):
				return "Expr";
			default:
				return "Unknown";
		}
	}

	static function complexTypeToTypeString(t:ComplexType):String {
		switch (t) {
			case TPath(p):
				return fullPath(p);
			case TFunction(args, ret):
				return "Function";
			case TAnonymous(fields):
				return "{}";
			case TParent(t):
				return complexTypeToTypeString(t);
			default:
				return "Unknown";
		}
	}

	static function fullPath(p:haxe.macro.TypePath):String {
		return (p.pack.length > 0 ? p.pack.join(".") + "." : "") + p.name;
	}
}
