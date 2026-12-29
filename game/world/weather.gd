# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Compact, repeatable 3D noise. Hardware trilinear interpolation provides
## continuous samples throughout a cloud, including across tile boundaries.
static var noise: ImageTexture3D


static func volume() -> ImageTexture3D:
	if noise:
		return noise
	const SIDE := 64
	var rng := RandomNumberGenerator.new()
	rng.seed = 39791
	var slices: Array[Image] = []
	for z in range(SIDE):
		var data := PackedByteArray()
		data.resize(SIDE * SIDE * 2)
		for index in range(0, data.size(), 4):
			data.encode_u32(index, rng.randi())
		slices.append(Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RG8, data))
	noise = ImageTexture3D.new()
	noise.create(Image.FORMAT_RG8, SIDE, SIDE, SIDE, false, slices)
	return noise
