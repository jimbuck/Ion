namespace Ion.Extensions.Graphics;

/// <summary>
/// Writes a <see cref="Screenshot"/> as an 8-bit RGBA PNG with the BCL's zlib, so screenshots need no image library (and
/// stay NativeAOT-clean on every backend).
/// </summary>
public static class PngWriter
{
	/// <summary>Writes <paramref name="screenshot"/> to <paramref name="stream"/> as PNG.</summary>
	public static void Write(Screenshot screenshot, Stream stream)
	{
		ArgumentNullException.ThrowIfNull(screenshot);
		ArgumentNullException.ThrowIfNull(stream);
		PngEncoder.Write(stream, screenshot.Width, screenshot.Height, screenshot.Rgba);
	}

	/// <summary>Encodes <paramref name="screenshot"/> as PNG bytes.</summary>
	public static byte[] Encode(Screenshot screenshot)
	{
		using var stream = new MemoryStream();
		Write(screenshot, stream);
		return stream.ToArray();
	}
}
