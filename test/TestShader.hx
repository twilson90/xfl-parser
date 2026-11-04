package test;

import openfl.display.GraphicsShader;
import openfl.utils.ByteArray;

@:keep
class TestShader extends GraphicsShader {
	@:glFragmentBody("
		// gl_FragColor = openfl_applyColorModifier(vec4(1.0, 0.0, 0.0, 1.0));
		gl_FragColor = openfl_applyColorModifier(openfl_baseColor());
	")

	public function new(code:ByteArray = null) {
		super(code);
	}

	override function __init():Void {
		super.__init();
	}
}
