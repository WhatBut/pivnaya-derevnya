import bpy

bpy.ops.preferences.addon_enable(module="blender_mcp")
try:
    bpy.ops.blendermcp.start_server()
    print("MCP_STARTUP_DONE", flush=True)
except Exception as exc:
    print("MCP_STARTUP_ERROR", repr(exc), flush=True)
