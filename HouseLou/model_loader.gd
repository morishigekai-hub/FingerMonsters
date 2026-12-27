@tool
extends RefCounted
## One losslessly packed GLB. No downloads or external decoder required.
const PATH = "res://HouseLou/Model/House-Lou.glb.zst"
const SIZE = 95295508

static func unpack() -> PackedByteArray:
 var packed_model := FileAccess.get_file_as_bytes(PATH)
 if packed_model.is_empty():
  push_error("Missing house model. Extract the whole ZIP, including HouseLou/Model.")
  return PackedByteArray()
 var raw := packed_model.decompress(SIZE, FileAccess.COMPRESSION_ZSTD)
 if raw.size() != SIZE or raw.slice(0,4).get_string_from_ascii() != "glTF" or raw.decode_u32(8) != SIZE:
  push_error("The house model is incomplete. Download the ZIP again.")
  return PackedByteArray()
 return raw

static func populate(doc: GLTFDocument, state: GLTFState) -> Error:
 var raw := unpack()
 if raw.is_empty():
  return ERR_FILE_CORRUPT
 return doc.append_from_buffer(raw, PATH.get_base_dir() + "/", state)
