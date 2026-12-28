namespace Ion.Extensions.Graphics;

/// <summary>
/// The stream handed to StbImageSharp: starts at the source's current position and treats a skip past the end (or
/// backwards) as the end, as stb_image does. Without this StbImageSharp never sees the end of some damaged JPEG files and
/// loops forever. Also compiled into Ion.Tools.Mcp, which has no engine dependency.
/// </summary>
internal sealed class StbStream : Stream
{
	private readonly Stream _source;
	private readonly long _start;

	public StbStream(Stream source)
	{
		if (!source.CanSeek)
		{
			var copy = new MemoryStream();
			source.CopyTo(copy);
			copy.Position = 0;
			source = copy;
		}

		_source = source;
		_start = source.Position;
		Length = source.Length - _start;
	}

	public override bool CanRead => true;

	public override bool CanSeek => true;

	public override bool CanWrite => false;

	public override long Length { get; }

	public override long Position
	{
		get => _source.Position - _start;
		set => Seek(value, SeekOrigin.Begin);
	}

	public override int Read(byte[] buffer, int offset, int count) => _source.Read(buffer, offset, count);

	public override int ReadByte() => _source.ReadByte();

	public override long Seek(long offset, SeekOrigin origin)
	{
		var target = origin switch
		{
			SeekOrigin.Begin => offset,
			SeekOrigin.Current => offset < 0 ? Length : Position + offset,
			_ => Length + offset,
		};
		if (target < 0 || target > Length) target = Length;
		return _source.Seek(_start + target, SeekOrigin.Begin) - _start;
	}

	public override void Flush() { }

	public override void SetLength(long value) => throw new NotSupportedException();

	public override void Write(byte[] buffer, int offset, int count) => throw new NotSupportedException();
}
