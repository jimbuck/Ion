using StbImageSharp;

namespace Ion.Extensions.Graphics;

/// <summary>
/// Decodes PNG, JPEG, BMP, TGA, GIF (first frame) and PSD images to straight-alpha RGBA8 with StbImageSharp, a managed
/// port of stb_image. The counterpart of <see cref="PngWriter"/>.
/// </summary>
public static class ImageDecoder
{
	/// <summary>Decodes <paramref name="stream"/> to 4 bytes (R, G, B, A) per pixel, rows top to bottom.</summary>
	/// <exception cref="InvalidDataException">The stream is not a supported image, or it is damaged.</exception>
	public static byte[] Decode(Stream stream, out int width, out int height)
	{
		ArgumentNullException.ThrowIfNull(stream);
		var image = _guard(stream, static s => ImageResult.FromStream(s, ColorComponents.RedGreenBlueAlpha));
		width = image.Width;
		height = image.Height;
		return image.Data;
	}

	/// <summary>Reads the size of the image in <paramref name="stream"/> from its header, without decoding the pixels.</summary>
	/// <exception cref="InvalidDataException">The stream is not a supported image.</exception>
	public static (int Width, int Height) ReadSize(Stream stream)
	{
		ArgumentNullException.ThrowIfNull(stream);
		var info = _guard(stream, static s => ImageInfo.FromStream(s)) ?? throw new InvalidDataException("The image format is not supported.");
		return (info.Width, info.Height);
	}

	private static T _guard<T>(Stream stream, Func<Stream, T> read)
	{
		// StbImageSharp rewinds to position 0 between format probes.
		using var copy = stream.CanSeek && stream.Position == 0 ? null : new MemoryStream();
		if (copy is not null)
		{
			stream.CopyTo(copy);
			copy.Position = 0;
		}

		try
		{
			return read(copy ?? stream);
		}
		// Damaged files surface as assorted exceptions from the decoder's internals.
		catch (Exception ex) when (ex is not (IOException or OutOfMemoryException))
		{
			throw new InvalidDataException($"The image is damaged or its format is not supported: {ex.Message}", ex);
		}
	}
}
