namespace Ion.Extensions.Graphics.Abstractions.Tests;

public class ImageDecoderTests
{
	// 4x2 images filled with (200, 40, 40).
	private const string Jpeg = "/9j/4AAQSkZJRgABAQEAYABgAAD/2wBDAAMCAgMCAgMDAwMEAwMEBQgFBQQEBQoHBwYIDAoMDAsKCwsNDhIQDQ4RDgsLEBYQERMUFRUVDA8XGBYUGBIUFRT/2wBDAQMEBAUEBQkFBQkUDQsNFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBT/wAARCAACAAQDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDxSiiivzc/tU//2Q==";
	private const string Bmp = "Qk1WAAAAAAAAADYAAAAoAAAABAAAAAIAAAABACAAAAAAAAAAAADEDgAAxA4AAAAAAAAAAAAAKCjI/ygoyP8oKMj/KCjI/ygoyP8oKMj/KCjI/ygoyP8=";

	private static byte[] Png(out byte[] pixels)
	{
		pixels = new byte[5 * 3 * 4];
		for (var i = 0; i < pixels.Length; i++) pixels[i] = (byte)(i * 4);
		return PngWriter.Encode(new Screenshot(5, 3, pixels));
	}

	[Fact]
	public void Png_RoundTripsWithStraightAlpha()
	{
		using var stream = new MemoryStream(Png(out var expected));

		Assert.Equal((5, 3), ImageDecoder.ReadSize(stream));
		stream.Position = 0;
		Assert.Equal(expected, ImageDecoder.Decode(stream, out var width, out var height));
		Assert.Equal((5, 3), (width, height));
	}

	[Theory]
	[InlineData(Jpeg)]
	[InlineData(Bmp)]
	public void OtherFormats_DecodeToOpaqueRgba(string base64)
	{
		var data = Convert.FromBase64String(base64);

		Assert.Equal((4, 2), ImageDecoder.ReadSize(new MemoryStream(data)));
		var pixels = ImageDecoder.Decode(new MemoryStream(data), out var width, out var height);

		Assert.Equal((4, 2), (width, height));
		Assert.Equal(4 * 2 * 4, pixels.Length);
		for (var i = 0; i < pixels.Length; i += 4)
		{
			Assert.InRange(pixels[i], 197, 203);
			Assert.InRange(pixels[i + 1], 37, 43);
			Assert.InRange(pixels[i + 2], 37, 43);
			Assert.Equal(255, pixels[i + 3]);
		}
	}

	[Fact]
	public void Stream_IsReadFromItsCurrentPosition()
	{
		var png = Png(out var expected);
		using var stream = new MemoryStream([1, 2, 3, .. png]) { Position = 3 };

		Assert.Equal(expected, ImageDecoder.Decode(stream, out _, out _));
	}

	[Fact]
	public void DamagedOrUnknownData_ThrowsInvalidData()
	{
		var png = Png(out _);

		Assert.Throws<InvalidDataException>(() => ImageDecoder.Decode(new MemoryStream("not an image"u8.ToArray()), out _, out _));
		Assert.Throws<InvalidDataException>(() => ImageDecoder.ReadSize(new MemoryStream("not an image"u8.ToArray())));
		Assert.Throws<InvalidDataException>(() => ImageDecoder.Decode(new MemoryStream(), out _, out _));
		Assert.Throws<InvalidDataException>(() => ImageDecoder.Decode(new MemoryStream(png[..(png.Length / 2)]), out _, out _));
	}

	[Fact]
	public async Task JpegCutShortInsideASegment_ThrowsInsteadOfHanging()
	{
		// The application segment claims 0x4810 bytes, more than the file holds.
		var data = Convert.FromBase64String(Jpeg);
		data[4] = 0x48;

		var limit = TimeSpan.FromSeconds(30);
		await Assert.ThrowsAsync<InvalidDataException>(() => Task.Run(() => ImageDecoder.ReadSize(new MemoryStream(data))).WaitAsync(limit));
		await Assert.ThrowsAsync<InvalidDataException>(() => Task.Run(() => ImageDecoder.Decode(new MemoryStream(data), out _, out _)).WaitAsync(limit));
	}
}
