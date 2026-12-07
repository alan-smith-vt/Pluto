using System;
using System.IO;
using System.Collections.Generic;
using System.Text;
using System.Globalization;
using System.Linq;
using System.Numerics;
using System.Web.Script.Serialization;

// Index type-esque class
public class AnlSection
{
	//get; set; to mark as "properties" to allow serialization

	public string Name { get; set; }            // e.g. "PRINT ELEMENT STRESSES"
	public long StartOffset { get; set; }       // byte offset to section header line
	public long EndOffset { get; set; }         // byte offset to next section (or EOF)
	public LengthUnit Length { get; set; }
	public ForceUnit Force { get; set; }
	
	public AnlSection(string name, long start)
	{
		Name = name;
		StartOffset = start;
		EndOffset = -1;
	}

	public AnlSection() { } //Default constructor for json serialization
}

public class AnlIndexer
{
	//Note even blocks we're not using are necessary to mark the end of a block we are using
	private static readonly string[] SectionMarkers = new string[]
	{
		"UNIT",
		"PRINT ELEMENT STRESSES",
		"PRINT MEMBER SECTION FORCES",
		"PRINT ELEMENT JOINT STRESSES",
		"PRINT JOINT DISPLACEMENTS",
		"JOINT COORDINATES",
		"MEMBER INCIDENCES",
		"ELEMENT INCIDENCES SHELL",
		"START GROUP DEFINITION",
		"ELEMENT PROPERTY",
		"LOAD",
		"PRINT MEMBER FORCES",
		"PRINT MEMBER",
		"MEMBER LOAD",
		"MEMBER PROPERTY",
		"ELEM THICKNESS",
		"DEFINE MATERIAL START",
		"CONSTANTS",
		"SUPPORTS",
		"MEMBER OFFSET",
		"MEMBER RELEASE",
		"ELEMENT OFFSET",
		"ELEMENT RELEASE",
		"LOAD",
		"ELEMENT LOAD",
		"JOINT LOAD",
		"PERFORM ANALYSIS",
		"FINISH"
	};

	// Commands that only end the section before them (2026-11-06, frame models). They match only on STAAD's command
	// echo ("  NN. TEXT"), as a whole word, so a section now ends where the next command starts instead of at the next
	// marker above: a PRINT MEMBER FORCES section no longer runs on through a support reaction print or the CHECK CODE
	// output, whose numeric rows read as member forces. EchoFirstMarkers are tried before SectionMarkers ("LOAD" would
	// take them), EchoOnlyMarkers after (the specific PRINT ... markers above win over the generic PRINT).
	private static readonly string[] EchoFirstMarkers = new string[]
	{
		"LOAD LIST",
		"REPEAT LOAD"
	};

	private static readonly string[] EchoOnlyMarkers = new string[]
	{
		"PRINT SUPPORT REACTION",
		"PRINT",
		"PARAMETER",
		"PARAMETERS",
		"CHECK CODE",
		"SELECT",
		"SET",
		"DEFINE",
		"PDELTA",
		"PERFORM",
		"STEEL",
		"CODE",
		"MEMBER TRUSS",
		"MEMBER TENSION",
		"MEMBER COMPRESSION",
		"MEMBER CABLE",
		"SPRING",
		"INACTIVE",
		"CHANGE",
		"CUT OFF",
		"START",
		"END"
	};

	// The input commands a .std needs marked as well (StaadInput, 2026-11-23): each ends the section before it. An .anl is
	// indexed as it always was, without them. Never "STAAD SPACE": every .anl page header starts with it.
	public static readonly string[] StdMarkers = new string[]
	{
		"DEFINE ENVELOPE",
		"END DEFINE ENVELOPE",
		"MEMBER TRUSS",
		"ELEMENT PLANE STRESS",
		"END GROUP DEFINITION",
		"END DEFINE MATERIAL",
		"DEFINE REFERENCE LOADS",
		"END DEFINE REFERENCE LOADS",
		"REFERENCE LOAD",
		"SELFWEIGHT",
		"TEMPERATURE LOAD",
		"SUPPORT DISPLACEMENT LOAD",
		"PDELTA"
	};

	private static readonly HashSet<byte> InterestingFirstBytes = BuildInterestingBytes();

	private static HashSet<byte> BuildInterestingBytes()
	{
		var set = new HashSet<byte>();
		foreach (string marker in SectionMarkers)
		{
			set.Add((byte)marker[0]);
		}
		foreach (string marker in EchoFirstMarkers)
		{
			set.Add((byte)marker[0]);
		}
		foreach (string marker in EchoOnlyMarkers)
		{
			set.Add((byte)marker[0]);
		}
		return set;
	}

	// // HashSet to support other matches later like "J" for joints
	// private static readonly HashSet<byte> InterestingFirstBytes = new HashSet<byte>
	// {
	// (byte)'P', (byte)'J', (byte)'M', (byte)'E', (byte)'S', (byte)'D', (byte)'L'
	// };

	// 	Streams the entire file, recording byte offsets of each section header
	public static List<AnlSection> IndexFile(string path)
	{
		return IndexFile(path, true, null);
	}

	// progress false draws no progress bar (a small file); extraMarkers (StdMarkers) are matched before the .anl's own
	public static List<AnlSection> IndexFile(string path, bool progress, string[] extraMarkers)
	{
		string[] markers = SectionMarkers;
		HashSet<byte> interesting = InterestingFirstBytes;
		bool echoMarkers = true;	// an .anl: the echo-only markers end sections too; a .std has no command echo
		if (extraMarkers != null && extraMarkers.Length > 0)
		{
			markers = extraMarkers.Concat(SectionMarkers).ToArray();
			interesting = new HashSet<byte>(markers.Select(m => (byte)m[0]));
			echoMarkers = false;
		}
		var sections = new List<AnlSection>();
		AnlSection current = null;
		long fileLength = new FileInfo(path).Length;
		const long progressInterval = 10L * 1024 * 1024; // 10MB
		int totalTicks = (int)(fileLength / progressInterval) + 1;
		long nextProgressAt = 0;
		ProgressBar pb = progress ? new ProgressBar(totalTicks, title: "ANL First Pass") : null;

		// 	Track position manually because StreamReader is not reliable for this
		//	use case
		using (var fs = new FileStream(path, FileMode.Open, FileAccess.Read,
							FileShare.Read, bufferSize: 1 << 20)) //1 MB buffer
		{
			long lineStartOffset = 0;

			var lineReader = new ByteTrackingLineReader(fs);//our custom class
			byte[] lineBuf = new byte[4096];
			int lineLen;

			while ((lineLen = lineReader.ReadLineBytes(lineBuf, out lineStartOffset)) >= 0)
			{
				// Progress update every ~10MB with progressBar
				if (lineStartOffset >= nextProgressAt)
				{
					if (pb != null) pb.Tick();
					nextProgressAt = lineStartOffset + progressInterval;
				}

				if (lineLen == 0)
					continue;

				// Skip leading whitespace in the raw bytes
				int start = 0;
				while (start < lineLen && (lineBuf[start] == (byte)' ' || lineBuf[start] == (byte)'\t'))
					start++;

				if (start >= lineLen)
					continue;

				byte firstByte = lineBuf[start];

				int contentStart = start;
				bool hasEcho = false;	// the line carries STAAD's "NN." command echo prefix
				// Section headers start with a non-zero number
				if (firstByte > (byte)'0' && firstByte <= (byte)'9')
				{
					// Scan for "1234." command number prefix
					int dotIdx = -1;
					for (int i = start; i < lineLen && i < start + 15; i++)
					{
						if (lineBuf[i] == (byte)'.')
						{
							dotIdx = i;
							break;
						}
						// We can have zeros in the command number prefix
						if (lineBuf[i] < (byte)'0' || lineBuf[i] > (byte)'9')
							break;
					}

					if (dotIdx > start)
					{
						hasEcho = true;
						contentStart = dotIdx + 1;
						while (contentStart < lineLen &&
							(lineBuf[contentStart] == (byte)' ' || lineBuf[contentStart] == (byte)'\t'))
						{
							contentStart++;
						}
					}
					else
					{
						// Pure numeric line with no dot - data row, skip
						continue;
					}
				}

				if (contentStart >= lineLen)
					continue;

				byte contentByte = lineBuf[contentStart];
				if (!interesting.Contains(contentByte))
					continue;

				// Strings are expensive
				string trimmed = Encoding.UTF8.GetString(lineBuf, contentStart, lineLen - contentStart);

				// Check if this line is a known section
				string matchedSection = MatchSectionHeader(trimmed, markers, hasEcho && echoMarkers, !echoMarkers);

				//if (lineStartOffset > 822742L && lineStartOffset < 1040117L)
				// Console.WriteLine("Testing");
				// Console.Error.WriteLine("@{0}: [{1}]", lineStartOffset, matchedSection);

				if (matchedSection != null)
				{
					// Close previous section
					if (current != null)
						current.EndOffset = lineStartOffset;
					current = new AnlSection(matchedSection, lineStartOffset);
					sections.Add(current);
					continue;
				}

				// TODO add checkpoint / sub chunk logic here if needed

			}

			// Close final sections
			if (current != null)
				current.EndOffset = fs.Length;
		}
		if (pb != null) pb.Finish();
		return sections;
	}

	// markers: the section markers of this file kind (an .anl's, or a .std's input commands before them). hasEcho: the line
	// carries STAAD's "NN." command echo, so the echo-only markers apply too (an .anl; a .std has no echo).
	// std: the file is a .std (an input file, no echo anywhere), where any PRINT command starts a section.
	private static string MatchSectionHeader(string trimmedLine, string[] markers, bool hasEcho, bool std)
	{
		string upper = trimmedLine.ToUpperInvariant();
		if (hasEcho)
		{
			for (int i = 0; i < EchoFirstMarkers.Length; i++)
			{
				if (StartsWithWord(upper, EchoFirstMarkers[i]))
					return EchoFirstMarkers[i];
			}
		}
		for (int i = 0; i < markers.Length; i++)
		{
			if (upper.StartsWith(markers[i]))
				return markers[i];
		}
		// a .std: any other PRINT command starts a section of its own (PRINT JOINT COORDINATES after END DEFINE ENVELOPE
		// was read as a line of that block, and refused)
		if (std && StartsWithWord(upper, "PRINT")) return "PRINT";
		if (hasEcho)
		{
			for (int i = 0; i < EchoOnlyMarkers.Length; i++)
			{
				if (StartsWithWord(upper, EchoOnlyMarkers[i]))
					return EchoOnlyMarkers[i];
			}
		}
		return null;
	}

	// "PRINT" matches "PRINT ANALYSIS RESULTS" but "SET" does not match "SETTLE"
	private static bool StartsWithWord(string upper, string marker)
	{
		if (!upper.StartsWith(marker)) return false;
		if (upper.Length == marker.Length) return true;
		char c = upper[marker.Length];
		return c == ' ' || c == '\t' || c == '\r';
	}
}

public static class AnlUnitStamper
{
	public static void StampUnits(string anlPath, List<AnlSection> sections)
	{
		LengthUnit curLength = LengthUnit.Inch; // Staad default
		ForceUnit curForce = ForceUnit.Kip; // Staad default
		
		foreach (AnlSection section in sections)
		{
			if (section.Name.ToUpperInvariant() == "UNIT")
			{
				string firstLine = ReadFirstLine(anlPath, section);
				ParseUnitLine(firstLine, ref curLength, ref curForce);
			}
			
			section.Length = curLength;
			section.Force = curForce;
		}		
	}
	
	// Helper Functions
	private static string ReadFirstLine(string anlPath, AnlSection section)
	{
		long length = section.EndOffset - section.StartOffset;
		byte[] buf = new byte[length];
		using (var fs = new FileStream(anlPath, FileMode.Open, FileAccess.Read, FileShare.Read))
		{
			fs.Seek(section.StartOffset, SeekOrigin.Begin);
			fs.Read(buf, 0, (int)length);
		}
		
		string text = Encoding.UTF8.GetString(buf);
		
		string[] cleanSplit = text.Split('\n');

		return cleanSplit[0];
	}

	private static void ParseUnitLine(string line, ref LengthUnit length, ref ForceUnit force)
	{
		// Console.WriteLine("Parsing Units line: " + line);
		string[] tokens = line.Split(new char[] { ' ', '\t', '\r', '\n' },
			StringSplitOptions.RemoveEmptyEntries);
		
		for (int i = 0; i < tokens.Length; i++)
		{
			string tok = tokens[i].ToUpperInvariant();
			// Console.WriteLine(string.Format("Checking token: {0}, length: {1}",tok,tok.Length));
			if (tok == "UNIT") continue;
			
			LengthUnit l;
			if (TryLength(tok, out l)) 
			{ 
				length = l; 
				// Console.WriteLine("Changed units to " + l);
				continue; 
			}
			
			ForceUnit f;
			if (TryForce(tok, out f)) 
			{
				force = f;
				// Console.WriteLine("Changed units to " + f);
				continue;
			}
			
			// unrecognized token, do nothing
		}
	}
	
	// TODO verify abbreviations for metric units
	internal static bool TryLength(string tok, out LengthUnit l)
	{
		l = LengthUnit.Inch;
		switch (tok)
		{
			case "INCH": case "INCHES": case "IN": l = LengthUnit.Inch; return true;
			case "FEET": case "FOOT": case "FT": l = LengthUnit.Foot; return true;
			case "METER": case "METRE": case "METERS": case "METRES": case "M": l = LengthUnit.Meter; return true;
			case "MMS": case "MM": l = LengthUnit.Millimeter; return true;
			case "CM": case "CMS": l = LengthUnit.Centimeter; return true;
			default: return false;
		}
	}
	
	internal static bool TryForce(string tok, out ForceUnit f)
	{
		f = ForceUnit.Kip;
		switch (tok)
		{
			case "POUND": case "POUNDS": case "LB": case "LBS": f = ForceUnit.Pound; return true;
			case "KIP": case "KIPS": f = ForceUnit.Kip; return true;
			case "KN": case "KNS": f = ForceUnit.KiloNewton; return true;
			case "NEWTON": case "NEWTONS": case "N": f = ForceUnit.Newton; return true;
			case "MTON": case "MTONS": f = ForceUnit.MetricTon; return true;
			default: return false;
		}
	}
}

// Manual line reader from FileStream while tracking exact byte offsets.
public class ByteTrackingLineReader
{
	private readonly FileStream _fs;
	private readonly byte[] _buf;
	private int _bufLen;
	private int _bufPos;
	private long _bufFileOffset; // file offset where _buf[0] was read from
	private readonly StringBuilder _sb;
	private bool _eof;

	public long Position { get { return _bufFileOffset + _bufPos; } }

	public ByteTrackingLineReader(FileStream fs, int bufferSize = 1 << 20)
	{
		_fs = fs;
		_buf = new byte[bufferSize];
		_bufLen = 0;
		_bufPos = 0;
		_bufFileOffset = 0;
		_sb = new StringBuilder(512);
		_eof = false;
	}

	// Reads one line of bytes. Returns count of bytes in the line
	// or -1 at EOF. Writes the bytes to the buffer as it goes
	public int ReadLineBytes(byte[] lineBuf, out long lineStartOffset)
	{
		lineStartOffset = _bufFileOffset + _bufPos;

		if (_eof && _bufPos >= _bufLen)
			return -1;

		int writePos = 0;
		bool foundLine = false;

		while (!foundLine)
		{
			if (_bufPos >= _bufLen)
			{
				_bufFileOffset = _fs.Position;
				_bufLen = _fs.Read(_buf, 0, _buf.Length);
				_bufPos = 0;

				if (_bufLen == 0)
				{
					_eof = true;
					return writePos > 0 ? writePos : -1;
				}
			}

			while (_bufPos < _bufLen)
			{
				byte b = _buf[_bufPos];
				if (b == (byte)'\n' || b == (byte)';')
				{
					_bufPos++;
					// Strip trailing \r
					if (writePos > 0 && lineBuf[writePos - 1] == (byte)'\r')
						writePos--;
					foundLine = true;
					break;
				}

				// Guard against extremely long lines
				if (writePos < lineBuf.Length)
					lineBuf[writePos++] = b;

				_bufPos++;
			}
		}

		return writePos;
	}
}

// ------ Navigation helpers -------------
public abstract class AnlBlockParser
{
	protected readonly string _path;
	protected readonly byte[] _lineBuf1 = new byte[4096];
	protected readonly byte[] _lineBuf2 = new byte[4096];
	protected readonly float[] _floatBuf = new float[20];
	protected ByteTrackingLineReader _reader;
	protected FileStream _fs;

	// Progress
	protected long _nextProgressAt;
	protected long _progressInterval;
	protected ProgressBar _pb;
	public bool Quiet;                      // no progress bar and no console lines (a .std: StaadInput)

	protected AnlBlockParser(string path) { _path = path; }

	// MVP of the script, skip past the useless lines as efficiently as possible
	// Combination of skip AND reading/returning the line that we skip to
	public int SkipToNextDataLine(long endOffset, byte[] targetBuf, bool acceptJ)
	{
		while (true)
		{
			long offset;
			int len = _reader.ReadLineBytes(targetBuf, out offset);
			if (len < 0 || offset >= endOffset) return -1;

			// Find first non-whitespace byte
			int start = 0;
			while (start < len && (targetBuf[start] == (byte)' ' || targetBuf[start] == (byte)'\t'))
				start++;
			if (start >= len) continue;

			byte b = targetBuf[start];
			if (b == (byte)'*') continue; // skip lines that start with comment
			// A comment in STAAD's echo of the input has the echo number before its star ("  12. * A PLATE OF 16 BY
			// 12 ..."). It was taken for a data line, and one with the right count of numbers in it was read as a
			// row (found on a probe's real output, 2026-12-03: a second joint 12). It is a comment here too.
			if (IsEchoedComment(targetBuf, start, len)) continue;

			bool isData = ((b >= (byte)'0' && b <= (byte)'9') || (b == (byte)'-'));
			bool isJoint = acceptJ && (b == (byte)'J');

			if (isData || isJoint)
			{
				return len;
			}
			// (the line is passed over as before; a parser may look at it on the way)
			OnSkippedLine(targetBuf, start, len);
		}
	}

	// The line is STAAD's echo of a comment: digits, a dot, blanks, then a star. A data row never is (the echo number
	// of a command is followed by the command, a number of a table by blanks and more numbers).
	private static bool IsEchoedComment(byte[] buf, int start, int len)
	{
		int i = start;
		while (i < len && buf[i] >= (byte)'0' && buf[i] <= (byte)'9') i++;
		if (i == start || i >= len || buf[i] != (byte)'.') return false;
		i++;
		while (i < len && (buf[i] == (byte)' ' || buf[i] == (byte)'\t')) i++;
		return i < len && buf[i] == (byte)'*';
	}

	// A line SkipToNextDataLine passes over: neither a data line nor a comment. Nothing is done with it here.
	// AnlStressParser reads the principal stresses of the record before it from such lines (2026-12-02).
	protected virtual void OnSkippedLine(byte[] buf, int start, int len) { }

	// Stand-alone read single line helper
	public int ReadNextLine(long endOffset, byte[] targetBuf)
	{
		long offset;
		int len = _reader.ReadLineBytes(targetBuf, out offset);
		if (len < 0 || offset >= endOffset) return -1;
		return len;
	}

	// Explicit line skip
	public void SkipLines(int count, long endOffset)
	{
		// Use _lineBuf1 as scratch - contents don't matter
		for (int i = 0; i < count; i++)
		{
			long offset;
			int len = _reader.ReadLineBytes(_lineBuf1, out offset);
			if (len < 0 || offset >= endOffset) return;
		}
	}

	// -----Float extraction from raw bytes ---------

	// Handles:
	//		- Whitespace-separated values 		"12.345 98.765"
	//		- Packed negatives (silly staad)	"12345-98.765"
	//		- Exponents (not sure if needed)	"1.23E+04"

	public static int ExtractFloats(byte[] buf, int start, int len, float[] output)
	{
		int count = 0;
		int i = start;
		int end = start + len;
		int numStart, numLen;

		while (count < output.Length && NextNumber(buf, ref i, end, out numStart, out numLen))
		{
			// TODO update this to do custom byte based string -> float parsing if slow
			string numStr = Encoding.UTF8.GetString(buf, numStart, numLen);
			float val;
			if (float.TryParse(numStr, NumberStyles.Float,
							CultureInfo.InvariantCulture, out val))
			{
				output[count++] = val; // Populate the output list (ref) with floats
			}
		}

		return count; // return count of numbers found
	}

	// The same numbers as doubles, as written (a .std's coordinates: StaadInput)
	public static int ExtractDoubles(byte[] buf, int start, int len, double[] output)
	{
		int count = 0;
		int i = start;
		int end = start + len;
		int numStart, numLen;

		while (count < output.Length && NextNumber(buf, ref i, end, out numStart, out numLen))
		{
			double val;
			if (double.TryParse(Encoding.UTF8.GetString(buf, numStart, numLen), NumberStyles.Float,
							CultureInfo.InvariantCulture, out val))
				output[count++] = val;
		}

		return count;
	}

	// The next number token from i (both of the above): false at the end of the line
	private static bool NextNumber(byte[] buf, ref int i, int end, out int numStart, out int numLen)
	{
		numStart = 0;
		numLen = 0;
		while (i < end)
		{
			// Skip whitespace
			while (i < end && (buf[i] == (byte)' ' || buf[i] == (byte)'\t'))
				i++;

			if (i >= end) break;

			// Check if this could start a number (not sure if + is needed)
			byte peek = buf[i];
			bool couldBeNumber = (peek >= (byte)'0' && peek <= (byte)'9')
								|| peek == (byte)'-'
								|| peek == (byte)'+'
								|| peek == (byte)'.';

			if (!couldBeNumber)
			{
				// Skip non-numeric token (e.g. "JOINT", column headers)
				while (i < end && buf[i] != (byte)' ' && buf[i] != (byte)'\t')
					i++;
				continue;
			}

			numStart = i;
			bool seenDigit = false;
			bool seenE = false;

			// Consume the leading sign, again not sure if + is needed
			if (buf[i] == (byte)'-' || buf[i] == (byte)'+')
				i++;

			while (i < end)
			{
				byte b = buf[i];

				if (b >= (byte)'0' && b <= (byte)'9')
				{
					seenDigit = true;
					seenE = false;
					i++;
				}
				else if (b == (byte)'.')
				{
					seenE = false;
					i++;
				}
				else if (b == (byte)'E' || b == (byte)'e')
				{
					seenE = true;
					i++;
					if (i < end && (buf[i] == (byte)'-' || buf[i] == (byte)'+'))
						i++;
				}
				else if (b == (byte)'-')
				{
					// Packed negative: "12.345-9.876"
					if (seenDigit && !seenE)
						break; // '-' starts next number
					else
						i++;
				}
				else if (b == (byte)' ' || b == (byte)'\t')
				{
					break; // space or tab delimited
				}
				else
				{
					// Unknown character - skip the rest of token and print to console because we messed up
					while (i < end && buf[i] != (byte)' ' && buf[i] != (byte)'\t')
						i++;
					//TODO print buf from numStart to numStart + numLen as string
					break;
				}
			}

			numLen = i - numStart;
			if (numLen > 0 && seenDigit)
				return true;
		}

		numStart = 0;
		numLen = 0;
		return false;
	}

	public void CheckProgress()
	{
		if (_pb != null && _reader.Position >= _nextProgressAt)
		{
			_pb.Tick();
			_nextProgressAt = _reader.Position + _progressInterval;
		}
	}

}

// Parse the stress chunk defined by two offsets
//	Supports joint and center stresses 
// Units converted for stresses, forces (TODO), and nodes
public class AnlStressParser : AnlBlockParser
{
	// Results
	public List<StressRecord> Stresses = new List<StressRecord>();

	// Working memory for the joint stress blocks: center stress entry provides
	// element ID and LC that apply to subsequent joint stress entries
	private int _currentElementId;
	private int _currentLoadCase;
	private Dictionary<int, Element> _elems;
	private CoordFrame _targetState;
	private bool _progress;
	private AnlSection _section;
	// The record the last pair of lines was read into (null: the pair gave none). The "TOP :" and "BOTT:" lines
	// that follow a pair are that record's own.
	private StressRecord _last;

	public AnlStressParser(string path) : base(path) { }

	// Beside the eight values, STAAD prints each point's principal stresses on two lines:
	//         TOP : SMAX=    1.23 SMIN=   -0.45 TMAX=    0.84 ANGLE=   12.3
	//         BOTT: SMAX=    0.45 SMIN=   -1.23 TMAX=    0.84 ANGLE=   12.3
	// They were passed over (they do not start with a number); they are kept on the record now. Each value is
	// found by its name, so a number that fills its field up to the = sign still reads. true: it was such a line.
	private bool TakePrincipal(byte[] buf, int start, int len)
	{
		if (_last == null || len - start < 5) return false;
		byte b0 = (byte)(buf[start] | 0x20), b1 = (byte)(buf[start + 1] | 0x20), b2 = (byte)(buf[start + 2] | 0x20);
		bool top = b0 == (byte)'t' && b1 == (byte)'o' && b2 == (byte)'p';
		bool bot = b0 == (byte)'b' && b1 == (byte)'o' && b2 == (byte)'t';
		if (!top && !bot) return false;
		string line = Encoding.ASCII.GetString(buf, start, len - start).ToUpperInvariant();
		string[] names = { "SMAX", "SMIN", "TMAX", "ANGLE" };
		float[] v = { float.NaN, float.NaN, float.NaN, float.NaN };
		bool any = false;
		for (int k = 0; k < names.Length; k++)
		{
			int at = line.IndexOf(names[k], StringComparison.Ordinal);
			if (at < 0) continue;
			int i = at + names[k].Length;
			while (i < line.Length && (line[i] == ' ' || line[i] == '=' || line[i] == '\t')) i++;
			int j = i;
			while (j < line.Length && (char.IsDigit(line[j]) || line[j] == '.' || line[j] == '-' || line[j] == '+' || ((line[j] == 'E') && j > i))) j++;
			float val;
			if (j > i && float.TryParse(line.Substring(i, j - i), NumberStyles.Float, CultureInfo.InvariantCulture, out val)) { v[k] = val; any = true; }
		}
		if (!any) return false;
		// the three stresses in the record's own units; the angle stays in degrees
		for (int k = 0; k < 3; k++)
			if (!float.IsNaN(v[k])) v[k] = (float)UnitConvert.ToStress(v[k], _section.Force, _section.Length);
		if (top) _last.Top = v; else _last.Bot = v;
		return true;
	}

	protected override void OnSkippedLine(byte[] buf, int start, int len) { TakePrincipal(buf, start, len); }

	// The one line after a pair, read as it always was (Trescat; in a joint table it may be a corner's "TOP :"
	// line), and looked at before it is let go.
	private void ReadLineAfterPair(long endOffset)
	{
		int len = ReadNextLine(endOffset, _lineBuf1);
		if (len < 0) return;
		int start = 0;
		while (start < len && (_lineBuf1[start] == (byte)' ' || _lineBuf1[start] == (byte)'\t')) start++;
		if (start < len) TakePrincipal(_lineBuf1, start, len);
	}

	public void ParseSection(AnlSection section, Dictionary<int, Element> elems, CoordFrame targetState, bool progress = true)
	{
		_elems = elems;
		_targetState = targetState;
		_progress = progress;
		_section = section;

		long bytesToRead = section.EndOffset - section.StartOffset;
		float bytesMB = (float)(bytesToRead / (1L * 1024 * 1024));
		_progressInterval = 10L * 1024 * 1024;
		_nextProgressAt = section.StartOffset + _progressInterval;
		int totalTicks = (int)(bytesToRead / _progressInterval) + 1;
		string title = string.Format("Parsing section: {0} ({1:F2}MB)", section.Name, bytesMB);

		if (progress) { _pb = new ProgressBar(totalTicks, title: title); }

		using (_fs = new FileStream(_path, FileMode.Open, FileAccess.Read,
									FileShare.Read, 1 << 20))
		{
			_fs.Seek(section.StartOffset, SeekOrigin.Begin);
			_reader = new ByteTrackingLineReader(_fs);

			long endOffset = section.EndOffset;
			bool isJointBlock = section.Name.Contains("JOINT");

			// Skip the PRINT command since it starts with a number
			SkipLines(1, endOffset);

			// Two modes, center and joint. Branch here based on supplied section name
			if (isJointBlock)
			{
				ParseJointStressBlock(endOffset);
			}
			else
			{
				ParseElementStressBlock(endOffset);
			}

			if (_progress) { _pb.Finish(); }
		}
	}

	// Entry for element stresses
	private void ParseElementStressBlock(long endOffset)
	{
		// Skip and read functions respect the endOffset of this chunk of data
		//	and return null when we reach the end of the data block
		while (true)
		{
			if (_progress) { CheckProgress(); }
			// 1. Skip to next line starting with a number or '-'
			int len1 = SkipToNextDataLine(endOffset, _lineBuf1, acceptJ: false);
			if (len1 == -1) break;

			// 1.5. Read the next line too
			int len2 = ReadNextLine(endOffset, _lineBuf2);
			if (len2 == -1) break;

			// 2. Parse these two lines as center stresses
			ParseStressPair(_lineBuf1, len1,
							_lineBuf2, len2,
							isJoint: false);

			// 3. Skip 1 line (Trescat)
			ReadLineAfterPair(endOffset);
		}
	}

	// Entry for joint stresses
	private void ParseJointStressBlock(long endOffset)
	{
		_currentElementId = -1;
		_currentLoadCase = -1;

		// Skip and read functions respect the endOffset of this chunk of data
		//	and return -1 when we reach the end of the data block
		while (true)
		{
			if (_progress) { CheckProgress(); }
			// 1. Skip to next line starting with a number or '-'
			int len1 = SkipToNextDataLine(endOffset, _lineBuf1, acceptJ: true);
			if (len1 == -1) break;

			// 1.5. Read the next line too
			int len2 = ReadNextLine(endOffset, _lineBuf2);
			if (len2 == -1) break;

			// Determine type by first non-whitespace byte
			//	i.e. joint or center stress entry (since joint blocks have both)
			int start = 0;
			while (start < len1 &&
					(_lineBuf1[start] == (byte)' ' || _lineBuf1[start] == (byte)'\t'))
				start++;

			byte firstByte = _lineBuf1[start];
			bool isJointLine = (firstByte == (byte)'J');

			// 2. Parse this line + next line as center stresses or joint stresses based on the above
			ParseStressPair(_lineBuf1, len1,
							_lineBuf2, len2,
							isJoint: isJointLine);

			// 3. Skip 1 line (Trescat)
			ReadLineAfterPair(endOffset);
		}
	}

	// Stress record extraction
	private void ParseStressPair(byte[] buf1, int len1, byte[] buf2, int len2, bool isJoint)
	{
		// Center stress pattern
		// Row 1: ElemId LC	SQX		SQY 	MX 	MY 	MXY 	(2 ints 5 floats)
		// Row 2: 			VONT	VONTB	SX	SY	SXY		(5 floats, skip first 2)
		// Row 3:			TRESCAT	TRESCAB					(skip line)

		// Joint stress pattern
		// Row 1: JOINT		SQX		SQY		MX	MY	MXY		(1 string, 5 floats)
		// Row 2:  nid		VONT	VONTB	SX	SY	SXY		(1 int, 5 floats, skip first 2 floats)
		// Row 3: TOP : SMAX ...							(skip line)

		_last = null;
		int n1 = ExtractFloats(buf1, 0, len1, _floatBuf);
		string debug = Encoding.UTF8.GetString(buf1, 0, len1);
		// Console.Error.WriteLine(debug);
		// Console.Error.WriteLine(string.Format("n1: {0}",n1));
		// Console.Error.WriteLine(string.Join(", ", _floatBuf));

		var rec = new StressRecord();

		// To get to a joint row we must have necessarily past a center stress row
		//	so element id and load case should be accurate in memory
		if (isJoint)
		{
			// Row 1: "JOINT" skipped by ExtractFloats -> SQX SQY MX MY MXY
			if (n1 < 5) return;

			rec.elemID = _currentElementId;
			rec.LC = _currentLoadCase;

			rec.Sf = new float[8];

			//				0	1	2	3	4	5	6	7
			//rec.Sf = 	[	Sx 	Sxy SQx Sy 	SQy	Mx	Mxy	My ]

			//				0	1	2	3	4
			//_floatBuf = [	SQx	SQy	Mx	My	Mxy ]

			rec.Sf[2] = _floatBuf[0]; // SQx
			rec.Sf[4] = _floatBuf[1]; // SQy
			rec.Sf[5] = _floatBuf[2]; // Mx
			rec.Sf[7] = _floatBuf[3]; // My
			rec.Sf[6] = _floatBuf[4]; // Mxy

			int n2 = ExtractFloats(buf2, 0, len2, _floatBuf);
			if (n2 < 6) return;

			//				0	1	2	3	4	5
			//_floatBuf = [	nid	~	~	Sx	Sy	Sxy]

			rec.node = (int)_floatBuf[0]; //node id
			rec.VonT = _floatBuf[1]; // VONT (was skipped)
			rec.VonB = _floatBuf[2]; // VONB (was skipped)
			rec.Sf[0] = _floatBuf[3]; // Sx
			rec.Sf[3] = _floatBuf[4]; // Sy
			rec.Sf[1] = _floatBuf[5]; // Sxy
		}

		// Center stress entry
		else
		{
			// For first element: 	ElemId 	LC SQX SQY MX MY MXY (7 floats)
			// Subsequent elements: 		LC SQX SQY MX MY MXY (6 floats)
			if (n1 == 7)
			{
				//					0	1	2	3	4	5	6
				//_floatBuf = [	ElemId 	LC	SQx	SQy	Mx	My	Mxy ]

				//				0	1	2	3	4	5	6	7
				//rec.Sf = 	[	Sx 	Sxy SQx Sy 	SQy	Mx	Mxy	My ]
				rec.elemID = (int)_floatBuf[0];
				rec.LC = (int)_floatBuf[1];
				rec.node = -1; //node id -1 for center
				rec.Sf = new float[8];

				rec.Sf[2] = _floatBuf[2]; // SQx
				rec.Sf[4] = _floatBuf[3]; // SQy
				rec.Sf[5] = _floatBuf[4]; // Mx
				rec.Sf[7] = _floatBuf[5]; // My
				rec.Sf[6] = _floatBuf[6]; // Mxy

				_currentElementId = rec.elemID;
			}
			else if (n1 >= 6)
			{
				rec.LC = (int)_floatBuf[0];
				rec.node = -1; //node id -1 for center
				rec.Sf = new float[8];

				rec.Sf[2] = _floatBuf[1]; // SQx
				rec.Sf[4] = _floatBuf[2]; // SQy
				rec.Sf[5] = _floatBuf[3]; // Mx
				rec.Sf[7] = _floatBuf[4]; // My
				rec.Sf[6] = _floatBuf[5]; // Mxy

				rec.elemID = _currentElementId;
			}
			else { return; }


			_currentLoadCase = rec.LC;

			int n2 = ExtractFloats(buf2, 0, len2, _floatBuf);
			if (n2 < 5) return;
			//				0	1	2	3	4
			//_floatBuf = [	~	~	Sx	Sy	Sxy]

			rec.VonT = _floatBuf[0]; // VONT (was skipped)
			rec.VonB = _floatBuf[1]; // VONB (was skipped)
			rec.Sf[0] = _floatBuf[2]; // Sx
			rec.Sf[3] = _floatBuf[3]; // Sy
			rec.Sf[1] = _floatBuf[4]; // Sxy
		}
		//Mutate stress record in place to lb / inch units
		UnitConvert.ConvertStressRecord(rec, _section.Force, _section.Length);
		rec.VonT = (float)UnitConvert.ToStress(rec.VonT, _section.Force, _section.Length);
		rec.VonB = (float)UnitConvert.ToStress(rec.VonB, _section.Force, _section.Length);
		rec.AssignMatrices();           //update matrices with float[] values
		rec.State = CoordFrame.Local;   //always local coordinates from STAAD
		// Safer thickness lookup;
		Element elem;
		if (_elems.TryGetValue(rec.elemID, out elem))
		{
			rec.t = elem.t;
			
			if (_targetState == CoordFrame.Reference)
			{
				rec.TransformToReference(_elems);
			}
			Stresses.Add(rec);
			_last = rec;
		}
		else
		{
			string msg = string.Format("Element {0} not found in ElementDict", rec.elemID);
			Console.WriteLine(msg);
			// throw new Exception();
			// Don't add to stressList
		}
		// rec.t = _elems[rec.elemID].t;   //assign thickness (already converted)
		
		
	}
}

public class AnlForceParser : AnlBlockParser
{
	public List<MemForce> Forces = new List<MemForce>();
	private int _currentMemberId;
	private int _currentLC;
	private Dictionary<int, Member> _mems;
	private CoordFrame _targetState;

	// true: the caller reads the print's units itself (AnlFrameReader), so the warning below is not printed
	public bool UnitsReadByCaller;
	// lines that hold 4 or more numbers yet are not a force row (7, 8 or 9 numbers): counted, never read (2026-11-24).
	// A caller that must not lose a row reports them (AnlFrameReader). Since 2026-11-25 a row of 7 or 8 numbers before
	// the section's first member row is one of them too: it belongs to no member (it was read as member 0, or as the
	// last member of the section before).
	public int SuspectRows;
	public List<string> SuspectSamples = new List<string>();

	public AnlForceParser(string path) : base(path) { }

	// STAAD's echo of an input line: its line number with a period, then the text ("  146. PRINT MEMBER FORCES LIST 1 TO
	// 20 31 TO 40", or a continued list "  147. 51 TO 60 71 TO 80"). It is never a force row, though it can hold 7, 8
	// or 9 numbers; a force row starts with a whole number (member, load or joint) and no period.
	static bool IsEchoLine(byte[] buf, int len)
	{
		int i = 0;
		while (i < len && (buf[i] == (byte)' ' || buf[i] == (byte)'\t')) i++;
		int digits = i;
		while (i < len && buf[i] >= (byte)'0' && buf[i] <= (byte)'9') i++;
		if (i == digits || i >= len || buf[i] != (byte)'.') return false;
		i++;
		return i >= len || buf[i] == (byte)' ' || buf[i] == (byte)'\t' || buf[i] == (byte)'\r' || buf[i] == (byte)'\n';
	}

	void Suspect(int len)
	{
		SuspectRows++;
		if (SuspectSamples.Count < 3) SuspectSamples.Add(Encoding.UTF8.GetString(_lineBuf1, 0, len).Trim());
	}

	public void ParseSection(AnlSection section, Dictionary<int, Member> mems, CoordFrame targetState)
	{
		_mems = mems;
		_targetState = targetState;
		if (!UnitsReadByCaller)
			Console.WriteLine("WARNING: MEMBER FORCE UNIT NORMALIZATION NOT SUPPORTED");

		// One day we'll abstract this all away...
		long bytesToRead = section.EndOffset - section.StartOffset;
		float bytesMB = (float)(bytesToRead / (1L * 1024 * 1024));
		_progressInterval = 10L * 1024 * 1024;
		_nextProgressAt = section.StartOffset + _progressInterval;
		int totalTicks = (int)(bytesToRead / _progressInterval) + 1;
		string title = string.Format("Parsing section: {0} ({1:F2}MB)", section.Name, bytesMB);

		_pb = new ProgressBar(totalTicks, title: title);

		using (_fs = new FileStream(_path, FileMode.Open, FileAccess.Read,
									FileShare.Read, 1 << 20))
		{
			_fs.Seek(section.StartOffset, SeekOrigin.Begin);
			_reader = new ByteTrackingLineReader(_fs);
			long endOffset = section.EndOffset;
			bool seenMember = false;     // a print's table starts with a member row

			while (true)
			{
				//Console.WriteLine("0");
				CheckProgress();
				int len = SkipToNextDataLine(endOffset, _lineBuf1, acceptJ: false);
				if (len <= 0) break;
				if (IsEchoLine(_lineBuf1, len)) continue;

				//Console.WriteLine("1");
				int n = ExtractFloats(_lineBuf1, 0, len, _floatBuf);
				int offset = 0;

				if (n == 9)
				{
					_currentMemberId = (int)_floatBuf[0];
					_currentLC = (int)_floatBuf[1];
					offset = 2;
					seenMember = true;
				}
				else if ((n == 8 || n == 7) && !seenMember)
				{
					Suspect(len);
					continue;
				}
				else if (n == 8)
				{
					_currentLC = (int)_floatBuf[0];
					offset = 1;
				}
				else if (n == 7)
				{
					offset = 0;
				}
				else
				{
					if (n >= 4) Suspect(len);
					continue;
				}

				//Console.WriteLine("2");
				var rec = new MemForce();
				rec.memID = _currentMemberId;
				rec.LC = _currentLC;
				rec.nodeID = (int)_floatBuf[offset];

				//Console.WriteLine("3");
				rec.Ff = new float[6];

				for (int i = 0; i < 6; i++) { rec.Ff[i] = _floatBuf[offset + i + 1]; }

				// TODO convert units
				rec.AssignMatrices();
				rec.State = CoordFrame.Local;   //always local coordinates from STAAD
				if (_targetState == CoordFrame.Reference)
				{
					rec.TransformToReference(_mems);
				}

				//Console.WriteLine("5");
				Forces.Add(rec);
			}
		}
		_pb.Finish();
	}
}

public class AnlDispParser : AnlBlockParser
{
	public List<Disp> Displacements = new List<Disp>();
	private int _currentNodeId;

	public AnlDispParser(string path) : base(path) { }

	public void ParseSection(AnlSection section)
	{
		// This should be in the constructor, but problem for later
		long bytesToRead = section.EndOffset - section.StartOffset;
		float bytesMB = (float)(bytesToRead / (1L * 1024 * 1024));
		_progressInterval = 10L * 1024 * 1024;
		_nextProgressAt = section.StartOffset + _progressInterval;
		int totalTicks = (int)(bytesToRead / _progressInterval) + 1;
		string title = string.Format("Parsing section: {0} ({1:F2}MB)", section.Name, bytesMB);

		_pb = new ProgressBar(totalTicks, title: title);

		using (_fs = new FileStream(_path, FileMode.Open, FileAccess.Read,
									FileShare.Read, 1 << 20))
		{
			_fs.Seek(section.StartOffset, SeekOrigin.Begin);
			_reader = new ByteTrackingLineReader(_fs);

			long endOffset = section.EndOffset;

			while (true)
			{
				CheckProgress();
				int len = SkipToNextDataLine(endOffset, _lineBuf1, acceptJ: false);
				if (len == -1) break;
				//Console.WriteLine("len = '{0}', line = '{1}'", len, Encoding.UTF8.GetString(_lineBuf1, 0, len));

				int n = ExtractFloats(_lineBuf1, 0, len, _floatBuf);

				int off = 0;
				// Line with node id + load, store the node id
				if (n >= 8)
				{
					_currentNodeId = (int)_floatBuf[0];
					off = 1;
				}
				// Expect minimum 6 disp/rot + load #
				if (n < 7)
				{
					continue;
				}

				var rec = new Disp();
				rec.node = _currentNodeId;
				rec.LC = (int)_floatBuf[off];
				rec.DR = new float[6];
				for (int i = 0; i < 6; i++)
				{
					// No conversion, always inches
					rec.DR[i] = (float)_floatBuf[off + 1 + i];
				}
				Displacements.Add(rec);
			}
			_pb.Finish();
		}
	}
}

public class AnlNodeParser : AnlBlockParser
{
	// Results
	public List<Node> Nodes = new List<Node>();
	// set (StaadInput): each joint's coordinates as written as well, doubles in the file's units
	public Dictionary<int, double[]> Exact;
	private readonly double[] _doubleBuf = new double[20];
	public AnlNodeParser(string path) : base(path) { }
	private AnlSection _section;

	public void ParseSection(AnlSection section)
	{
		_section = section;
		long bytesToRead = section.EndOffset - section.StartOffset;
		float bytesMB = (float)(bytesToRead / (1L * 1024 * 1024));
		_progressInterval = 10L * 1024 * 1024;
		_nextProgressAt = section.StartOffset + _progressInterval;
		int totalTicks = (int)(bytesToRead / _progressInterval) + 1;
		string title = string.Format("Parsing section: {0} ({1:F2}MB)", section.Name, bytesMB);

		_pb = Quiet ? null : new ProgressBar(totalTicks, title: title);

		using (_fs = new FileStream(_path, FileMode.Open, FileAccess.Read,
									FileShare.Read, 1 << 20))
		{
			_fs.Seek(section.StartOffset, SeekOrigin.Begin);
			_reader = new ByteTrackingLineReader(_fs);

			long endOffset = section.EndOffset;

			// Parse joint data
			ParseNodeBlock(endOffset);

			if (_pb != null) _pb.Finish();
		}
	}

	public Dictionary<int, Node> GetNodeDict()
	{
		return Nodes.ToDictionary(n => n.id);
	}

	// Entry for joint coordinate data
	private void ParseNodeBlock(long endOffset)
	{
		// Skip and read functions respect the endOffset of this chunk of data
		// and return null when we reach the end of the data block
		while (true)
		{
			CheckProgress();
			// 1. Skip to next line starting with a number or '-'
			int len1 = SkipToNextDataLine(endOffset, _lineBuf1, acceptJ: false);
			if (len1 == -1) break;
			// Console.WriteLine("len1: {0}, buf: {1}", len1, Encoding.UTF8.GetString(_lineBuf1, 0, len1));

			// 2. Parse joint data
			int n1 = ExtractFloats(_lineBuf1, 0, len1, _floatBuf);
			// Console.WriteLine("n1: {0}, buf: {1}", n1, _floatBuf[0]);

			byte lineNumOffset;

			//If we have two nodes in one line, the second won't have the line number in front of it
			if (n1 == 5) { lineNumOffset = 1; } else if (n1 == 4) { lineNumOffset = 0; } else continue;

			// 3. Assemble node object
			if ((n1 == 5) || (n1 == 4))
			{
				Node rec = new Node();
				//_floatBuf[0] is line number when present, otherwise everything shifts by one
				rec.id = (int)_floatBuf[lineNumOffset];
				rec.xyz = new Vector3(
					_floatBuf[lineNumOffset + 1],
					_floatBuf[lineNumOffset + 2],
					_floatBuf[lineNumOffset + 3]
				);
				
				// Convert to inches
				rec.xyz.X = (float)UnitConvert.ToInch(rec.xyz.X, _section.Length);
				rec.xyz.Y = (float)UnitConvert.ToInch(rec.xyz.Y, _section.Length);
				rec.xyz.Z = (float)UnitConvert.ToInch(rec.xyz.Z, _section.Length);
				Nodes.Add(rec);
				if (Exact != null)
				{
					ExtractDoubles(_lineBuf1, 0, len1, _doubleBuf);
					Exact[rec.id] = new double[] { _doubleBuf[lineNumOffset + 1], _doubleBuf[lineNumOffset + 2], _doubleBuf[lineNumOffset + 3] };
				}
			}
		}
	}
}

public class AnlGeomParser : AnlBlockParser
{
	public List<Member> Members = new List<Member>();
	public List<Element> Elements = new List<Element>();
	public readonly List<int> NoThickness = new List<int>();     // Quiet: elements with no thickness, not printed
	private Dictionary<int, Node> _nodes;
	private Dictionary<int, float> _thickness;
	private Dictionary<int, float[]> _memberSections;

	public AnlGeomParser(string path) : base(path) { }

	// NOT USED
	public Dictionary<int, Element> GetElementDict()
	{
		return Elements.ToDictionary(n => n.id);
	}

	// NOT USED
	public Dictionary<int, Member> GetMemberDict()
	{
		return Members.ToDictionary(n => n.id);
	}

	public void ParseElementSection(AnlSection section, Dictionary<int, Node> nodes, Dictionary<int, float> thickness)
	{
		_nodes = nodes;
		_thickness = thickness;

		//One day this will be in an abstract wrapper...
		long bytesToRead = section.EndOffset - section.StartOffset;
		float bytesMB = (float)(bytesToRead / (1L * 1024 * 1024));
		_progressInterval = 10L * 1024 * 1024;
		_nextProgressAt = section.StartOffset + _progressInterval;
		int totalTicks = (int)(bytesToRead / _progressInterval) + 1;
		string title = string.Format("Parsing section: {0} ({1:F2}MB)", section.Name, bytesMB);
		_pb = Quiet ? null : new ProgressBar(totalTicks, title: title);

		using (_fs = new FileStream(_path, FileMode.Open, FileAccess.Read,
									FileShare.Read, 1 << 20))
		{
			_fs.Seek(section.StartOffset, SeekOrigin.Begin);
			_reader = new ByteTrackingLineReader(_fs);

			long endOffset = section.EndOffset;

			// Parse element data
			ParseElementBlock(endOffset);

			if (_pb != null) _pb.Finish();
		}
	}

	public void ParseMemberSection(AnlSection section, Dictionary<int, Node> nodes, Dictionary<int, float[]> memberSections)
	{
		_nodes = nodes;
		_memberSections = memberSections;

		//One day this will be in an abstract wrapper...
		long bytesToRead = section.EndOffset - section.StartOffset;
		float bytesMB = (float)(bytesToRead / (1L * 1024 * 1024));
		_progressInterval = 10L * 1024 * 1024;
		_nextProgressAt = section.StartOffset + _progressInterval;
		int totalTicks = (int)(bytesToRead / _progressInterval) + 1;
		string title = string.Format("Parsing section: {0} ({1:F2}MB)", section.Name, bytesMB);
		_pb = Quiet ? null : new ProgressBar(totalTicks, title: title);

		using (_fs = new FileStream(_path, FileMode.Open, FileAccess.Read,
									FileShare.Read, 1 << 20))
		{
			_fs.Seek(section.StartOffset, SeekOrigin.Begin);
			_reader = new ByteTrackingLineReader(_fs);

			long endOffset = section.EndOffset;

			// Parse member data
			ParseMemberBlock(endOffset);

			if (_pb != null) _pb.Finish();
		}
	}

	private void ParseElementBlock(long endOffset)
	{
		// Skip and read functions respect the endOffset of this chunk of data
		// and return null when we reach the end of the data block
		while (true)
		{
			CheckProgress();
			// 1. Skip to next line starting with a number or '-'
			int len1 = SkipToNextDataLine(endOffset, _lineBuf1, acceptJ: false);
			if (len1 == -1) break;
			//Console.WriteLine("len1: {0}, buf: {1}", len1, Encoding.UTF8.GetString(_lineBuf1, 0, len1));

			// 2. Parse element data
			int n1 = ExtractFloats(_lineBuf1, 0, len1, _floatBuf);
			//Console.WriteLine("n1: {0}, buf: {1}", n1, _floatBuf[0]);

			//If we have two nodes in one line, the subsequent ones won't have the line number in front of it
			// But we can't check by number of values because
			//line#, id, n1, n2, n3 == 5 AND id, n1, n2, n3, n4 == 5 too
			int lineNumOffset = FirstTokenHasDot(_lineBuf1, len1) ? 1 : 0;

			// 3. Assemble element object
			if ((n1 == 4) || (n1 == 5) || (n1 == 6))
			{
				Element rec = new Element();
				//_floatBuf[0] should be line number
				rec.id = (int)_floatBuf[lineNumOffset];

				rec.nNodes = (byte)(n1 - lineNumOffset - 1); //total floats - line number (if present) - element id
															 //rec.t = _thickness[rec.id]; // Lookup thickness
				float t;
				if (!_thickness.TryGetValue(rec.id, out t))
				{
					// throw new KeyNotFoundException(string.Format("Element {0} has no thickness in _thickness dictionary (which is of size {1}.)", rec.id, _thickness.Count));
					if (Quiet) NoThickness.Add(rec.id);
					else Console.WriteLine(string.Format("Element {0} has no thickness in _thickness dictionary (which is of size {1}.)", rec.id, _thickness.Count));
					t = 0;
				}
				rec.t = t;
				rec.n = new Node[4];
				for (int i = 0; i < rec.nNodes; i++)
				{
					Node n = new Node();
					n.id = (int)_floatBuf[i + lineNumOffset + 1]; //skip the line # (if present) and element #
					n.xyz = _nodes[n.id].xyz; //Pass by value because Vector3 is a struct
					rec.n[i] = n;
				}
				rec.ComputeRotationMat();
				Elements.Add(rec);
			}
		}
	}

	private void ParseMemberBlock(long endOffset)
	{
		while (true)
		{
			CheckProgress();
			// 1. Skip to next line starting with a number or '-'
			int len1 = SkipToNextDataLine(endOffset, _lineBuf1, acceptJ: false);
			if (len1 == -1) break;
			//Console.WriteLine("len1: {0}, buf: {1}", len1, Encoding.UTF8.GetString(_lineBuf1, 0, len1));

			// 2. Parse member data
			int n1 = ExtractFloats(_lineBuf1, 0, len1, _floatBuf);
			//Console.WriteLine("n1: {0}, buf: {1}", n1, _floatBuf[0]);

			int lineNumOffset = FirstTokenHasDot(_lineBuf1, len1) ? 1 : 0;

			// 3. Assemble member object
			if ((n1 == 3) || (n1 == 4))
			{
				Member rec = new Member();
				//_floatBuf[0] should be line number
				rec.id = (int)_floatBuf[lineNumOffset];

				rec.n = new Node[2];
				for (int i = 0; i < 2; i++)
				{
					Node n = new Node();
					n.id = (int)_floatBuf[i + lineNumOffset + 1]; //skip the line # (if present) and member #
					n.xyz = _nodes[n.id].xyz; //Pass by value because Vector3 is a struct
					rec.n[i] = n;
				}
				rec.ComputeRotationMat();

				// Assign property if a prismatic section was defined
				float[] sect;
				if (_memberSections.TryGetValue(rec.id, out sect))
					rec.sect = sect;

				Members.Add(rec);
			}
		}
	}

	private static bool FirstTokenHasDot(byte[] buf, int len)
	{
		// Between the first non-space and the first following space, is there a dot?
		int i = 0;
		if (len <= 0) return false;
		while (i < len && (buf[i] == (byte)' ' || buf[i] == (byte)'\t'))
		{
			i++;
		}

		while (i < len && buf[i] != (byte)' ' && buf[i] != (byte)'\t')
		{
			if (buf[i] == (byte)'.') return true;
			i++;
		}
		return false;
	}

}

// Text based parsers for the short complex sections
public class AnlGroupParser
{
	public Dictionary<string, List<int>> Groups;
	public Dictionary<int, float> Thickness;
	public Dictionary<int, float[]> MemberSections;
	public Dictionary<int, string> LoadCaseNames = new Dictionary<int, string>();
	public Dictionary<string, string> GroupKinds = new Dictionary<string, string>();   // group -> the kind line above it (JOINT, MEMBER, ELEMENT ...)
	public List<string> GroupOrder = new List<string>();                              // groups as defined
	public Dictionary<int, double> ThicknessExact = new Dictionary<int, double>();    // as written, in the file's units
	private string _path;

	public AnlGroupParser(string path)
	{
		_path = path;
		Groups = new Dictionary<string, List<int>>();
		MemberSections = new Dictionary<int, float[]>(); //Member id -> [YD, ZD]
		Thickness = new Dictionary<int, float>();
	}

	public void ParseGroups(AnlSection section)
	{
		string[] tokens = Tokenize(ReadAndCleanSection(section));

		int i = 0;
		string kind = null;
		while (i < tokens.Length)
		{
			if (tokens[i].StartsWith("_"))
			{
				// Console.WriteLine("Found a group! {0}",tokens[i]);
				string name = tokens[i];
				i++;
				Groups[name] = ParseIdRange(tokens, ref i);
				if (kind != null) GroupKinds[name] = kind;
				if (!GroupOrder.Contains(name)) GroupOrder.Add(name);
				// Console.WriteLine("Added {0} ids to group: {1}",Groups[name].Count,name);
			}
			else
			{
				string up = tokens[i].ToUpperInvariant();
				if (up == "JOINT" || up == "MEMBER" || up == "ELEMENT" || up == "SOLID" || up == "GEOMETRY" || up == "FLOOR")
					kind = up;
				i++;
			}
		}
	}

	public void ParseThickness(AnlSection section)
	{
		string[] tokens = Tokenize(ReadAndCleanSection(section));
		var pendingIds = new List<int>();
		int i = 0;

		while (i < tokens.Length)
		{
			if (tokens[i].Equals("THICKNESS", StringComparison.OrdinalIgnoreCase))
			{
				i++;
				float t;
				float.TryParse(tokens[i], System.Globalization.NumberStyles.Float,
								System.Globalization.CultureInfo.InvariantCulture, out t);
				double exact;
				double.TryParse(tokens[i], System.Globalization.NumberStyles.Float,
								System.Globalization.CultureInfo.InvariantCulture, out exact);
				// Convert to inches
				t = (float)UnitConvert.ToInch(t, section.Length);
				i++;
				foreach (int id in pendingIds)
				{
					Thickness[id] = t;
					ThicknessExact[id] = exact;
				}

				pendingIds.Clear();
			}
			else if (tokens[i].StartsWith("_"))
			{
				string groupName = tokens[i].ToUpperInvariant();
				i++;
				List<int> groupIds;
				if (Groups.TryGetValue(groupName, out groupIds))
					pendingIds.AddRange(groupIds);
			}
			else
			{
				List<int> ids = ParseIdRange(tokens, ref i);

				if (ids.Count > 0)
				{
					pendingIds.AddRange(ids);
				}
				else
				{
					i++;
				}
			}
		}
	}

	// TODO UNITS
	public void ParseMemberProperties(AnlSection section)
	{
		string[] tokens = Tokenize(ReadAndCleanSection(section));
		var pendingIds = new List<int>();
		int i = 0;

		while (i < tokens.Length)
		{
			if (tokens[i].StartsWith("_"))
			{
				string groupName = tokens[i].ToUpperInvariant();
				i++;
				pendingIds.Clear();
				List<int> groupIds;
				if (Groups.TryGetValue(groupName, out groupIds))
					pendingIds.AddRange(groupIds);

			}
			else if (tokens[i].Equals("PRIS", StringComparison.OrdinalIgnoreCase))
			{
				i++;
				float yd = 0;
				float zd = 0;

				// Parse key-value pairs until next group or end
				while (i < tokens.Length && !tokens[i].StartsWith("_"))
				{
					if (tokens[i].Equals("YD", StringComparison.OrdinalIgnoreCase))
					{
						i++;
						// Console.WriteLine("tokens[{0}]: {1}; tokens[{2}]: {3}",i-1,tokens[i-1],i,tokens[i]);
						float.TryParse(tokens[i], System.Globalization.NumberStyles.Float,
							System.Globalization.CultureInfo.InvariantCulture, out yd);
					}
					else if (tokens[i].Equals("ZD", StringComparison.OrdinalIgnoreCase))
					{
						i++;
						float.TryParse(tokens[i], System.Globalization.NumberStyles.Float,
							System.Globalization.CultureInfo.InvariantCulture, out zd);
					}
					i++;
				}
				
				yd = (float)UnitConvert.ToInch(yd, section.Length);
				zd = (float)UnitConvert.ToInch(zd, section.Length);
				
				foreach (int id in pendingIds)
					MemberSections[id] = new float[] { yd, zd };
			}
			else
			{
				// Not PRIS - skip until next group name
				while (i < tokens.Length && !tokens[i].StartsWith("_"))
					i++;
			}
		}
	}

	public void ParseLoadCaseNames(AnlSection section)
	{
		long length = section.EndOffset - section.StartOffset;
		byte[] buf = new byte[length];

		using (var fs = new FileStream(_path, FileMode.Open, FileAccess.Read, FileShare.Read))
		{
			fs.Seek(section.StartOffset, SeekOrigin.Begin);
			fs.Read(buf, 0, (int)length);
		}

		string text = Encoding.UTF8.GetString(buf);
		string[] lines = text.Split(new[] { '\r', '\n' },
							StringSplitOptions.RemoveEmptyEntries);
		string line = lines[0]; //Every "LOAD" section is a single line followed by stuff we don't want

		int dotIdx = line.IndexOf('.');
		if (dotIdx < 0) { return; }
		;

		string after = line.Substring(dotIdx + 1).TrimStart();

		// Extract LC #, must be properly numeric (skip R1 and similar)
		string rest;
		if (after.StartsWith("LOAD COMB "))
		{
			rest = after.Substring(10).TrimStart(); // Skip the word "LOAD COMB "
		}
		else if (after.StartsWith("LOAD COMBINATION "))
		{
			rest = after.Substring(17).TrimStart(); // Skip the word "LOAD COMBINATION "
		}
		else if (after.StartsWith("LOAD "))
		{
			rest = after.Substring(5).TrimStart(); // Skip the word "LOAD "
		}
		else { return; }

		int numEnd = 0;
		while (numEnd < rest.Length && rest[numEnd] >= '0' && rest[numEnd] <= '9') { numEnd++; }
		if (numEnd == 0) { return; }

		// This will throw an error if we managed to extract a non-number
		int lcId = int.Parse(rest.Substring(0, numEnd));
		string name = rest.Substring(numEnd).Trim();

		LoadCaseNames[lcId] = name;
	}

	// Hacked together solution for parsing supports and returning a
	// "JointStresses" dictionary for plotting in the visualizer. Soil
	// springs are encoded as displacements and stresses are stored as
	// zero to avoid needing an overload method in the viewer writer.
	public Dictionary<int, Dictionary<int, float[]>> ParseSupports(AnlSection section)
	{
		string text = ReadAndCleanSection(section);
		string[] rawLines = text.Split('\n');
		List<Disp> DispList = new List<Disp>();
		Dictionary<int, Dictionary<int, float[]>> JointStressesDict;

		// First pass: join continuation lines (lines ending with '-')
		List<string> lines = new List<string>();
		StringBuilder current = new StringBuilder();
		for (int i = 0; i < rawLines.Length; i++)
		{
			string trimmed = rawLines[i].TrimEnd();
			if (trimmed.EndsWith("-"))
			{
				current.Append(trimmed.Substring(0, trimmed.Length - 1));
				current.Append(' ');
			}
			else
			{
				current.Append(trimmed);
				lines.Add(current.ToString());
				current.Clear();
			}
		}

		if (current.Length > 0)
		{
			lines.Add(current.ToString());
		}

		foreach (string line in lines)
		{
			var tokens = line.Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
			if (tokens.Length == 0) continue;

			// Collect all leading integer tokens as node IDs, expanding TO ranges
			List<int> nodes = new List<int>();
			int idx = 0;
			while (idx < tokens.Length)
			{
				if (tokens[idx] == "TO")
				{
					int end = int.Parse(tokens[idx + 1]);
					int start = nodes[nodes.Count - 1] + 1;
					for (int n = start; n <= end; n++)
					{
						nodes.Add(n);
					}
					idx += 2;
				}
				else
				{
					int n;
					if (int.TryParse(tokens[idx], out n))
					{
						nodes.Add(n);
						idx++;
					}
					else
					{
						break;
					}
				}

			}

			if (nodes.Count == 0) continue;

			// Parse K-values from the remainder

			float[] DR = new float[6];

			for (int i = 1; i < tokens.Length; i++)
			{
				int slot;
				switch (tokens[i])
				{
					case "KFX": slot = 0; break;
					case "KFY": slot = 1; break;
					case "KFZ": slot = 2; break;
					case "KMX": slot = 3; break;
					case "KMY": slot = 4; break;
					case "KMZ": slot = 5; break;
					default: continue;
				}
				DR[slot] = float.Parse(tokens[++i]);
			}

			foreach (int node in nodes)
			{
				var disp = new Disp();
				disp.node = node;
				disp.DR = DR;
				disp.LC = 1;
				DispList.Add(disp);
			}
		}

		// DispDict = DispList
		// .GroupBy(d => d.node)
		// .ToDictionary(
		// g => g.Key,
		// g => g.ToDictionary(d => d.LC));


		JointStressesDict = BuildStressDict(DispList);

		return JointStressesDict;
	}

	// Helper for the above
	private Dictionary<int, Dictionary<int, float[]>> BuildStressDict(List<Disp> DispList)
	{
		var jointStresses = new Dictionary<int, Dictionary<int, float[]>>();
		var lcDict = new Dictionary<int, float[]>();
		int LC = DispList[0].LC;
		foreach (var disp in DispList)
		{
			var padded = new float[14];
			Array.Copy(disp.DR, 0, padded, 8, 6);
			lcDict[disp.node] = padded;
		}
		jointStresses[LC] = lcDict;
		return jointStresses;
	}

	// Helper Functions
	private string ReadAndCleanSection(AnlSection section)
	{
		long length = section.EndOffset - section.StartOffset;
		byte[] buf = new byte[length];
		using (var fs = new FileStream(_path, FileMode.Open, FileAccess.Read, FileShare.Read))
		{
			fs.Seek(section.StartOffset, SeekOrigin.Begin);
			fs.Read(buf, 0, (int)length);
		}
		
		string text = Encoding.UTF8.GetString(buf);
		
		string[] cleanSplit = text.Split('\n');
		var kept = new System.Collections.Generic.List<string>(cleanSplit.Length);
		foreach (string line in cleanSplit)
		{
			if (line.Length > 0 && (line.StartsWith(" \f") || line.StartsWith("  **WARNING")))
			{
				// Console.WriteLine(string.Format("Dropped FF or Warning line: {0}", line));
				continue;
			}
			kept.Add(line);
		}
		string clean = string.Join("\n", kept);
		
		clean = clean.Replace("-\r\n", " ").Replace("-\n", " ");
		
		// drop entire lines that start with form feed (staad page break character)
		// clean = string.Join("\n",
			// clean.Split('\n').Where(line => !line.TrimStart().StartsWith("STAAD SPACE")));
			
		

		// Strip STAAD line numbers (digits followed by dot)
		clean = System.Text.RegularExpressions.Regex.Replace(clean, @"\b\d+\.(?!\d)\s*", " ");
		
		// Console.WriteLine(string.Format("clean string: {0}",clean));
		return clean;
	}

	private string[] Tokenize(string clean)
	{
		return clean.Split(new[] { ' ', '\t', '\r', '\n' },
							StringSplitOptions.RemoveEmptyEntries);
	}

	// A section as STAAD reads its commands (a .std; numbered: an .anl's echo of its input): one entry per command, its
	// continuation lines (ending "-") joined, ";" separating commands, page breaks and warnings dropped; the comment lines
	// ("*") just before a command are kept with it. The section's own command is the first entry.
	public List<StaadCommand> Commands(AnlSection section, bool numbered) { return Commands(section, numbered, null); }

	// tail (when given): the comment lines after the section's last command, as written. They stand before the next
	// section's own command, which is the next section's first entry: the caller hands them on (StaadInput.Read).
	public List<StaadCommand> Commands(AnlSection section, bool numbered, List<string> tail)
	{
		long length = section.EndOffset - section.StartOffset;
		byte[] buf = new byte[length];
		using (var fs = new FileStream(_path, FileMode.Open, FileAccess.Read, FileShare.Read))
		{
			fs.Seek(section.StartOffset, SeekOrigin.Begin);
			fs.Read(buf, 0, (int)length);
		}
		var o = new List<StaadCommand>();
		var comments = new List<string>();
		var rawComments = new List<string>();
		var open = new StringBuilder();
		foreach (string raw in Encoding.UTF8.GetString(buf).Split('\n'))
		{
			if (raw.StartsWith(" \f") || raw.StartsWith("  **WARNING")) continue;
			string line = raw.TrimEnd('\r');
			if (numbered) line = LineNumber.Replace(line, "");
			line = line.Trim();
			if (line.Length == 0) continue;
			if (line[0] == '*') { comments.Add(line.Substring(1).Trim()); rawComments.Add(line); continue; }
			string[] parts = line.Split(';');
			for (int k = 0; k < parts.Length; k++)
			{
				string p = parts[k].Trim();
				if (k == parts.Length - 1 && p.EndsWith("-")) { open.Append(p.Substring(0, p.Length - 1)).Append(' '); continue; }
				open.Append(p);
				string text = open.ToString().Trim();
				open.Clear();
				if (text.Length == 0) continue;
				var c = new StaadCommand(text);
				c.Comments.AddRange(comments);
				c.Raw.AddRange(rawComments);
				comments.Clear();
				rawComments.Clear();
				o.Add(c);
			}
		}
		if (open.ToString().Trim().Length > 0)
		{
			var c = new StaadCommand(open.ToString().Trim());
			c.Comments.AddRange(comments);
			c.Raw.AddRange(rawComments);
			rawComments.Clear();
			o.Add(c);
		}
		if (tail != null) tail.AddRange(rawComments);
		return o;
	}

	private static readonly System.Text.RegularExpressions.Regex LineNumber = new System.Text.RegularExpressions.Regex(@"^\s*\d+\.(?!\d)\s*");

	private List<int> ParseIdRange(string[] tokens, ref int i)
	{
		var ids = new List<int>();
		int val = 0;
		while (i < tokens.Length)
		{
			//End condition is failing to parse an int or finding the next underscore
			bool startsUnderscore = tokens[i].StartsWith("_");
			bool isNumber = int.TryParse(tokens[i], out val);
			if (startsUnderscore || !isNumber)
			{
				break;
			}

			ids.Add(val);
			i++;

			if (i < tokens.Length && tokens[i].Equals("TO", StringComparison.OrdinalIgnoreCase))
			{
				i++;
				int to = int.Parse(tokens[i]);
				for (int r = ids[ids.Count - 1] + 1; r <= to; r++)
					ids.Add(r);
				i++;
			}
		}
		return ids;
	}

}

// ------ The input commands of a .std (2026-11-23) -------------

// One STAAD command, as AnlGroupParser.Commands reads it
public sealed class StaadCommand
{
	public readonly string Text;
	public readonly string[] Tokens;
	public readonly List<string> Comments = new List<string>();   // the comment lines just before it, "*" removed
	public readonly List<string> Raw = new List<string>();        // the same lines as written, "*" and all (kept verbatim)

	public StaadCommand(string text)
	{
		Text = text;
		// at any kind of blank (a no-break space pasted in looks like a space, and would leave "TYPE STEEL" one word)
		Tokens = text.Split((char[])null, StringSplitOptions.RemoveEmptyEntries);
	}
}

// Comment lines of a .std with the command they stood before (StaadInput.Notes, 2026-12-07): a model read into the
// frame workbook and written again keeps the engineer's comments, each with the item of that command (StdToFrame).
public sealed class StaadNote
{
	public string Section;                            // the section the command is in (MEMBER PROPERTY, LOAD, MEMBER LOAD ...)
	public bool Head;                                 // the command is the section's own (its heading)
	public string Text;                               // the command, as StaadCommand has it
	public string[] Tokens;
	public StaadLoad Load;                            // the load the command belongs to (a load's heading, block or line)
	public string Material;                           // the material being defined (a line of DEFINE MATERIAL)
	public bool Output;                               // the command is one of the output and design commands (StaadInput.Output)
	public int Nth;                                   // (an output command) which of the file's commands of these words it is, from 1
	public List<string> Lines = new List<string>();   // the comment lines as written
}

// A command of the form most STAAD data takes: an id list, then what applies to it ("1 2 5 TO 9 PRIS AX 1 ...",
// "101 FIXED BUT MX", "5 START 0 0 6"); CONSTANTS turn it round ("BETA 90 MEMB 3": Spec BETA 90, Ids 3)
public sealed class StaadSpec
{
	public List<int> Ids = new List<int>();
	public bool All;                                  // CONSTANTS ... ALL
	public string[] Spec = new string[0];
	public string Table;                              // MEMBER PROPERTY's table, its block's (AMERICAN, 'US (AISC 2023).db3')
	public string Text;                               // as written
	public List<string> Comments = new List<string>();
}

// DEFINE MATERIAL's ISOTROPIC name and its lines (E, POISSON, G, DENSITY, ALPHA, DAMP; TYPE; STRENGTH FY .. FU ..)
public sealed class StaadMaterial
{
	public string Name;
	public readonly Dictionary<string, double> Values = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase);
	public string Type;
	public readonly Dictionary<string, double> Strength = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase);
	public bool Converted;                            // under a later UNIT: its numbers converted to the first's (their digits no longer the file's)
}

// A load: a reference load (LOAD R1 ...), a primary load (LOAD 1 ...) or a combination (LOAD COMBINATION [SRSS | ABS] n);
// its blocks in order (SELFWEIGHT, JOINT LOAD, MEMBER LOAD, TEMPERATURE LOAD, REFERENCE LOAD, SUPPORT DISPLACEMENT LOAD;
// a combination's factor lines as one COMBINATION block)
public sealed class StaadLoad
{
	public string Kind;                               // reference, primary, combination
	public string Id;                                 // R1, 1
	public string LoadType = "";                      // LOADTYPE's words
	public string Title = "";                         // TITLE's text (a combination: its name)
	public string Method = "";                        // a combination's SRSS / ABS
	public string Text;
	public readonly List<StaadBlock> Blocks = new List<StaadBlock>();
}

// DEFINE ENVELOPE's line "<load list> ENVELOPE i [TYPE t]" (TR.40): the loads, the envelope's number and its type
public sealed class StaadEnvelope
{
	public int Number;
	public string Type = "";                          // STRENGTH, SERVICEABILITY, CONNECTION, COLUMN, STRESS ... ("" none)
	public readonly List<int> Loads = new List<int>();
	public string Text;
}

public sealed class StaadBlock
{
	public string Name;                               // SELFWEIGHT, JOINT LOAD ...
	public string[] Head = new string[0];             // the words after the block's own command (SELFWEIGHT Y -1: Y -1)
	public readonly List<StaadSpec> Lines = new List<StaadSpec>();
}

// The input commands of a .std as data: what the .anl reader already reads -- the index (with the .std's own markers,
// AnlIndexer.StdMarkers), units, joints, member and plate incidences, groups and plate thicknesses -- with its own parsers,
// and text parsers for the commands an .anl never needed (materials, member properties, constants, offsets, releases,
// trusses, supports, loads, the analysis). Syntax only: what a command means is the caller's (StdToFrame, the frame
// model). Numbers are as written in the first UNIT's units; one under a later UNIT is converted to them by what it is
// (a length, a force, a stress, a weight per volume ...; Converted names the sections). The output and design commands
// (every PRINT, and what follows the analysis but its load combinations) are kept in Output, as written, with the UNIT
// in force at the analysis first when it is not the first UNIT. A command it does not take is listed in Unread as
// written, never dropped.
public sealed class StaadInput
{
	public string Path;
	public List<AnlSection> Sections;
	public readonly List<string> Header = new List<string>();          // comment lines before the first command, "*" removed
	public readonly List<string> Preamble = new List<string>();        // the commands before UNIT (STAAD SPACE, INPUT WIDTH)
	public readonly List<string> JobInformation = new List<string>();  // START JOB INFORMATION ... END JOB INFORMATION (STAAD's own, a record only)
	public readonly List<string[]> Units = new List<string[]>();       // each UNIT command's words after UNIT
	public readonly List<int> JointIds = new List<int>();              // as defined
	public readonly Dictionary<int, double[]> Joints = new Dictionary<int, double[]>();   // STAAD X Y Z as written
	public readonly List<int[]> Members = new List<int[]>();           // id, joint i, joint j
	public readonly List<int[]> Plates = new List<int[]>();            // id, its joints
	public readonly List<int> PlaneStress = new List<int>();
	public readonly List<int> Truss = new List<int>();
	public Dictionary<string, List<int>> Groups;
	public Dictionary<string, string> GroupKinds;
	public List<string> GroupOrder;
	public Dictionary<int, double> Thickness;                            // plate -> its thickness as written
	public readonly List<StaadMaterial> Materials = new List<StaadMaterial>();
	public string PropertyTable;                                        // MEMBER PROPERTY's table (AMERICAN)
	public readonly List<StaadSpec> MemberProperties = new List<StaadSpec>();
	public readonly List<StaadSpec> ElementProperties = new List<StaadSpec>();
	public readonly List<StaadSpec> Constants = new List<StaadSpec>();
	public readonly List<StaadSpec> Offsets = new List<StaadSpec>();
	public readonly List<StaadSpec> Releases = new List<StaadSpec>();
	public readonly List<StaadSpec> Supports = new List<StaadSpec>();
	public readonly List<StaadLoad> Loads = new List<StaadLoad>();
	public readonly List<StaadEnvelope> Envelopes = new List<StaadEnvelope>();   // DEFINE ENVELOPE, before or after the analysis
	public string Analysis;                                             // PERFORM ANALYSIS, PDELTA 30 ANALYSIS SMALLDELTA ...
	public bool Finished;                                               // FINISH
	public readonly List<string> Unread = new List<string>();           // "<command>" or "<section>: <command>"
	public readonly List<string> EarlyPrints = new List<string>();      // PRINT commands before the analysis (they are in Output too)
	public readonly List<StaadNote> Notes = new List<StaadNote>();      // the comment lines, each with the command it stood before
	public readonly List<string> Top = new List<string>();              // the comment lines before the first section that are not Pluto's header, as written
	public readonly List<string> EndNotes = new List<string>();         // the comment lines after the last command read
	public readonly List<string> Repeated = new List<string>();         // a material's line written twice with the same content, taken once
	// output and design commands: every PRINT, and what follows the analysis (LOAD LIST, PARAMETER, CHECK CODE ...) but
	// its load combinations and FINISH, as written. Not the model: listed, never read as it
	public readonly List<string> Output = new List<string>();
	public string AnalysisPrint;                                        // PERFORM ANALYSIS's PRINT option, as written
	// units: every number is read in the first UNIT's (BaseLength, BaseForce); a command under a later UNIT is converted
	// to them (Converted: "<command> (<its UNIT>)", the first of each section)
	public LengthUnit BaseLength = LengthUnit.Inch;
	public ForceUnit BaseForce = ForceUnit.Kip;
	public readonly List<string> Converted = new List<string>();
	double kL = 1, kF = 1;                                              // the section's length and force, in the base's
	string unitText = "";

	static readonly CultureInfo Inv = CultureInfo.InvariantCulture;
	static bool Is(string a, string b) { return string.Equals(a, b, StringComparison.OrdinalIgnoreCase); }
	// the group kinds of START GROUP DEFINITION (AnlGroupParser's)
	static readonly string[] KindWords = { "JOINT", "MEMBER", "ELEMENT", "GEOMETRY", "FLOOR", "SOLID" };
	// the model's own commands: after the analysis one is a change for a second analysis, never output
	static readonly HashSet<string> Model = new HashSet<string> { "JOINT COORDINATES", "MEMBER INCIDENCES", "ELEMENT INCIDENCES SHELL", "ELEMENT PLANE STRESS",
		"MEMBER TRUSS", "START GROUP DEFINITION", "END GROUP DEFINITION", "DEFINE MATERIAL START", "END DEFINE MATERIAL", "MEMBER PROPERTY", "ELEMENT PROPERTY",
		"ELEM THICKNESS", "CONSTANTS", "MEMBER OFFSET", "MEMBER RELEASE", "ELEMENT OFFSET", "ELEMENT RELEASE", "SUPPORTS", "DEFINE REFERENCE LOADS",
		"END DEFINE REFERENCE LOADS", "LOAD", "SELFWEIGHT", "JOINT LOAD", "MEMBER LOAD", "ELEMENT LOAD", "TEMPERATURE LOAD", "REFERENCE LOAD",
		"SUPPORT DISPLACEMENT LOAD", "PERFORM ANALYSIS", "PDELTA" };
	// the commands whose numbers have units
	static readonly HashSet<string> Numeric = new HashSet<string> { "JOINT COORDINATES", "MEMBER PROPERTY", "ELEMENT PROPERTY", "CONSTANTS", "MEMBER OFFSET",
		"MEMBER RELEASE", "SUPPORTS", "DEFINE MATERIAL START", "JOINT LOAD", "MEMBER LOAD", "SUPPORT DISPLACEMENT LOAD" };

	public static StaadInput Read(string path)
	{
		var s = new StaadInput { Path = path };
		s.Sections = AnlIndexer.IndexFile(path, false, AnlIndexer.StdMarkers);
		AnlUnitStamper.StampUnits(path, s.Sections);
		s.Head();
		var grp = new AnlGroupParser(path);
		// groups and thicknesses first: an id list may name a group, and plates take their thickness
		foreach (var sec in s.Sections) if (sec.Name == "START GROUP DEFINITION") grp.ParseGroups(sec);
		s.Groups = grp.Groups; s.GroupKinds = grp.GroupKinds; s.GroupOrder = grp.GroupOrder;
		var firstUnitSec = s.Sections.FirstOrDefault(x => x.Name == "UNIT");
		foreach (var sec in s.Sections)
		{
			if (sec.Name != "ELEMENT PROPERTY") continue;
			var before = new Dictionary<int, double>(grp.ThicknessExact);
			grp.ParseThickness(sec);
			double k = firstUnitSec == null ? 1 : UnitConvert.Length(1, sec.Length, firstUnitSec.Length);
			if (k != 1)
				foreach (var kv in grp.ThicknessExact.ToList())
				{
					double old;
					if (!before.TryGetValue(kv.Key, out old) || old != kv.Value) grp.ThicknessExact[kv.Key] = Round(kv.Value * k, kv.Value.ToString("R", Inv));
				}
		}
		s.Thickness = grp.ThicknessExact;
		Dictionary<int, Node> nodes = null;
		StaadLoad load = null;
		bool reference = false, after = false;
		var firstUnit = s.Sections.FirstOrDefault(x => x.Name == "UNIT");
		if (firstUnit != null) { s.BaseLength = firstUnit.Length; s.BaseForce = firstUnit.Force; }
		bool unitsChange = s.Sections.Where(x => x.Name == "UNIT").Select(x => x.Length.ToString() + x.Force.ToString()).Distinct().Count() > 1;
		var convertedSections = new HashSet<string>();
		var carry = new List<string>();
		string noteMaterial = null;
		var outSeen = new Dictionary<string, int>(StringComparer.Ordinal);
		foreach (var sec in s.Sections)
		{
			var tail = new List<string>();
			var cmds = grp.Commands(sec, false, tail);
			if (cmds.Count == 0) { carry.AddRange(tail); continue; }
			var head = cmds[0];
			var rest = cmds.Skip(1).ToList();
			string name = sec.Name;
			// the comments left at the end of the section before stand before this one's command
			if (carry.Count > 0) { head.Raw.InsertRange(0, carry); carry.Clear(); }
			carry.AddRange(tail);
			// every comment is kept with its command (a load's own heading below, once the load is read)
			bool loadHead = name == "LOAD" && !(head.Tokens.Length > 1 && Is(head.Tokens[1], "LIST"));
			for (int ci = 0; ci < cmds.Count; ci++)
			{
				var c = cmds[ci];
				if (name == "DEFINE MATERIAL START" && c.Tokens.Length == 2 && Is(c.Tokens[0], "ISOTROPIC")) noteMaterial = c.Tokens[1];
				if (loadHead) continue;
				bool output = name == "DEFINE ENVELOPE" || name == "END DEFINE ENVELOPE" ? false
				            : after ? name != "FINISH" && !(name == "LOAD" && !Is(head.Tokens.Length > 1 ? head.Tokens[1] : "", "LIST"))
				                    : name.StartsWith("PRINT") || name == "LOAD" || ((name == "PERFORM ANALYSIS" || name == "PDELTA") && ci > 0);
				int nth = 0;
				if (output)
				{
					string words = System.Text.RegularExpressions.Regex.Replace(c.Text, @"\s+", " ").Trim().ToUpperInvariant();
					outSeen.TryGetValue(words, out nth);
					outSeen[words] = ++nth;
				}
				if (c.Raw.Count == 0) continue;
				s.Notes.Add(new StaadNote { Section = name, Head = ci == 0, Text = c.Text, Tokens = c.Tokens, Load = Block.Contains(name) ? load : null,
				                            Material = name == "DEFINE MATERIAL START" ? noteMaterial : null, Output = output, Nth = nth, Lines = c.Raw.ToList() });
			}
			s.kL = UnitConvert.Length(1, sec.Length, s.BaseLength); s.kF = UnitConvert.Force(1, sec.Force, s.BaseForce);
			bool converts = s.kL != 1 || s.kF != 1;
			if (converts && !after && Numeric.Contains(name) && convertedSections.Add(name + "|" + s.unitText)) s.Converted.Add(name + " (UNIT " + s.unitText + ")");
			// after the analysis: its load combinations; output and design commands listed; a model command refused
			if (name == "DEFINE ENVELOPE") { s.EnvelopesIn(rest); continue; }
			if (name == "END DEFINE ENVELOPE") { s.None(name, rest); continue; }
			if (after && name != "FINISH")
			{
				if (name == "LOAD" && head.Tokens.Length > 1 && (Is(head.Tokens[1], "COMBINATION") || Is(head.Tokens[1], "COMB"))) { s.NoteLoad(cmds, s.LoadIn(head, rest, false, true)); continue; }
				if (name == "UNIT" || name.StartsWith("PRINT") || (name == "LOAD" && head.Tokens.Length > 1 && Is(head.Tokens[1], "LIST")) || !Model.Contains(name))
				{
					foreach (var c in cmds) s.Output.Add(c.Text);
					continue;
				}
				foreach (var c in cmds) s.Unread.Add(c.Text + " (after the analysis: a model change for a second one)");
				continue;
			}
			switch (name)
			{
				case "UNIT":
				{
					string[] words = head.Tokens.Skip(1).ToArray();
					s.Units.Add(words);
					s.unitText = string.Join(" ", words);
					LengthUnit lu; ForceUnit fu;
					foreach (string w in words)
						if (unitsChange && !AnlUnitStamper.TryLength(w.ToUpperInvariant(), out lu) && !AnlUnitStamper.TryForce(w.ToUpperInvariant(), out fu))
							s.Unread.Add(head.Text + " (" + w + ": a unit Pluto does not convert, and the units change along the file)");
					s.None(name, rest);
					break;
				}
				case "JOINT COORDINATES": nodes = s.JointsIn(sec, rest); break;
				case "MEMBER INCIDENCES": s.Incidences(sec, rest, nodes, true); break;
				case "ELEMENT INCIDENCES SHELL": s.Incidences(sec, rest, nodes, false); break;
				case "ELEMENT PLANE STRESS": s.IdLines(name, rest, s.PlaneStress); break;
				case "MEMBER TRUSS": s.IdLines(name, rest, s.Truss); break;
				case "START GROUP DEFINITION":
					foreach (var c in rest)
						if (!(c.Tokens.Length == 1 && KindWords.Any(k => Is(c.Text, k))) && !(c.Tokens[0].StartsWith("_") && s.AllIds(c.Tokens, 1)))
							s.Unread.Add(name + ": " + c.Text);
					break;
				case "DEFINE MATERIAL START": s.MaterialsIn(rest); break;
				case "MEMBER PROPERTY":
				{
					// each block its own table: STAAD 2025 writes a block per database ('US (AISC 2023).db3')
					string table = string.Join(" ", head.Tokens.Skip(2).ToArray());
					if (s.PropertyTable == null) s.PropertyTable = table;
					int from = s.MemberProperties.Count;
					s.Specs(name, rest, s.MemberProperties);
					for (int k = from; k < s.MemberProperties.Count; k++) s.MemberProperties[k].Table = table;
					break;
				}
				case "ELEMENT PROPERTY": s.Specs(name, rest, s.ElementProperties); break;
				case "CONSTANTS": s.ConstantsIn(rest); break;
				case "MEMBER OFFSET": s.Specs(name, rest, s.Offsets); break;
				case "MEMBER RELEASE": s.Specs(name, rest, s.Releases); break;
				case "SUPPORTS": s.Specs(name, rest, s.Supports); break;
				case "END GROUP DEFINITION": case "END DEFINE MATERIAL": s.None(name, rest); break;
				case "DEFINE REFERENCE LOADS": reference = true; load = null; s.None(name, rest); break;
				case "END DEFINE REFERENCE LOADS": reference = false; load = null; s.None(name, rest); break;
				case "LOAD":
					if (head.Tokens.Length > 1 && Is(head.Tokens[1], "LIST")) { load = null; foreach (var c in cmds) s.Output.Add(c.Text); break; }
					load = s.LoadIn(head, rest, reference, false);
					s.NoteLoad(cmds, load);
					break;
				case "SELFWEIGHT": case "JOINT LOAD": case "MEMBER LOAD": case "TEMPERATURE LOAD": case "REFERENCE LOAD": case "SUPPORT DISPLACEMENT LOAD":
					s.BlockIn(name, head, rest, load);
					break;
				case "PERFORM ANALYSIS": case "PDELTA":
				{
					// PERFORM ANALYSIS [PRINT ...]: the analysis; its PRINT option is output
					int pr = Array.FindIndex(head.Tokens, x => Is(x, "PRINT"));
					s.Analysis = pr < 0 ? head.Text : string.Join(" ", head.Tokens.Take(pr).ToArray());
					if (pr >= 0) s.AnalysisPrint = string.Join(" ", head.Tokens.Skip(pr).ToArray());
					// what follows reads in the units in force here: the first UNIT's when the model is written again
					string baseText = s.Units.Count > 0 ? string.Join(" ", s.Units[0]) : "";
					if (s.unitText.Length > 0 && !Is(s.unitText, baseText)) s.Output.Add("UNIT " + s.unitText);
					foreach (var c in rest) s.Output.Add(c.Text);
					after = true;
					break;
				}
				case "FINISH": s.Finished = true; break;
				default:
					if (name.StartsWith("PRINT")) { foreach (var c in cmds) { s.Output.Add(c.Text); s.EarlyPrints.Add(c.Text); } break; }
					foreach (var c in cmds) s.Unread.Add(c.Text);
					break;
			}
			if (s.Finished) break;
		}
		s.EndNotes.AddRange(carry);
		return s;
	}

	// the sections that hold a load's data (BlockIn)
	static readonly HashSet<string> Block = new HashSet<string> { "SELFWEIGHT", "JOINT LOAD", "MEMBER LOAD", "TEMPERATURE LOAD", "REFERENCE LOAD", "SUPPORT DISPLACEMENT LOAD" };

	// a load's own section (LOAD n ..., LOAD COMBINATION n ...): the comments of its heading and of its own lines
	void NoteLoad(List<StaadCommand> cmds, StaadLoad made)
	{
		// (a combination is read into Loads and not handed back: it is the one just added)
		if (made == null && Loads.Count > 0 && Loads[Loads.Count - 1].Text == cmds[0].Text) made = Loads[Loads.Count - 1];
		for (int ci = 0; ci < cmds.Count; ci++)
			if (cmds[ci].Raw.Count > 0)
				Notes.Add(new StaadNote { Section = "LOAD", Head = ci == 0, Text = cmds[ci].Text, Tokens = cmds[ci].Tokens, Load = made, Lines = cmds[ci].Raw.ToList() });
	}

	// the comments and commands before the first section
	void Head()
	{
		long end = Sections.Count > 0 ? Sections[0].StartOffset : new FileInfo(Path).Length;
		byte[] buf = new byte[end];
		using (var fs = new FileStream(Path, FileMode.Open, FileAccess.Read, FileShare.Read)) fs.Read(buf, 0, (int)end);
		bool job = false;
		foreach (string raw in Encoding.UTF8.GetString(buf).Split('\n'))
		{
			string line = raw.Trim();
			if (line.Length == 0) continue;
			if (line[0] == '*')
			{
				// Pluto's own header starts "Written by Pluto" and runs to the first section; what stands before it is the
				// engineer's opening block (a file Pluto did not write: every line)
				string body = line.Substring(1).Trim();
				if (Header.Count == 0 && !body.StartsWith("Written by Pluto", StringComparison.Ordinal)) Top.Add(line);
				else Header.Add(body);
				continue;
			}
			if (Is(line, "START JOB INFORMATION")) { job = true; continue; }
			if (job) { if (Is(line, "END JOB INFORMATION")) job = false; else JobInformation.Add(line); continue; }
			foreach (string p in line.Split(';')) if (p.Trim().Length > 0) Preamble.Add(p.Trim());
		}
		if (job) Unread.Add("START JOB INFORMATION (no END JOB INFORMATION)");
	}

	void None(string section, List<StaadCommand> rest)
	{
		foreach (var c in rest) Unread.Add(section + ": " + c.Text);
	}

	// ---- units: a number under a later UNIT in the first UNIT's units: the shortest text, at least as many digits as it
	// is written with, that is the converted value to 12 significant digits (FEET 10.5 is INCHES 126; KSF 4176000 is
	// KSI 29000; INCHES 8 is FEET 0.666666666667)

	static string Fmt(double v, string asWritten)
	{
		string m = asWritten.TrimStart('+', '-');
		int e = m.IndexOfAny(new[] { 'E', 'e' });
		if (e >= 0) m = m.Substring(0, e);
		int digits = Math.Max(1, m.Replace(".", "").TrimStart('0').Length);
		for (int n = digits; n <= 15; n++)
		{
			string t = v.ToString("G" + n.ToString(Inv), Inv);
			double back = double.Parse(t, NumberStyles.Float, Inv);
			if (Math.Abs(back - v) <= 5e-13 * Math.Abs(v)) return t;
		}
		return v.ToString("R", Inv);
	}

	static double Round(double v, string asWritten) { return double.Parse(Fmt(v, asWritten), NumberStyles.Float, Inv); }

	void Scale(string[] t, int i, double k)
	{
		double v;
		if (k != 1 && i < t.Length && Number(t[i], out v)) t[i] = Fmt(v * k, t[i]);
	}

	// E, G: a stress; DENSITY: a weight per volume; POISSON, ALPHA, DAMP, BETA: no units
	double MaterialFactor(string key)
	{
		if (Is(key, "E") || Is(key, "G")) return kF / (kL * kL);
		if (Is(key, "DENSITY")) return kF / (kL * kL * kL);
		return 1;
	}

	// a command's numbers by what they are: the section's length and force (kL, kF) in the base's
	void ToBase(string section, string[] t)
	{
		if (kL == 1 && kF == 1) return;
		double L = kL, F = kF;
		switch (section)
		{
			case "MEMBER PROPERTY":
			{
				bool taper = false;
				for (int i = 0; i < t.Length; i++)
				{
					string u = t[i].ToUpperInvariant();
					if (u == "TAPERED") { taper = true; continue; }
					if (taper) { Scale(t, i, L); continue; }
					int pw = u == "AX" || u == "AY" || u == "AZ" ? 2 : u == "IX" || u == "IY" || u == "IZ" ? 4 : u == "YD" || u == "ZD" || u == "YB" || u == "ZB" || u == "SP" ? 1 : 0;
					if (pw > 0) Scale(t, ++i, Math.Pow(L, pw));
				}
				break;
			}
			case "ELEMENT PROPERTY": case "MEMBER OFFSET":
				for (int i = 0; i < t.Length; i++) Scale(t, i, L);
				break;
			case "CONSTANTS":
				if (t.Length == 2) Scale(t, 1, MaterialFactor(t[0]));
				break;
			case "MEMBER RELEASE": case "SUPPORTS":
				for (int i = 0; i < t.Length; i++)
				{
					string u = t[i].ToUpperInvariant();
					if (u == "KFX" || u == "KFY" || u == "KFZ") Scale(t, ++i, F / L);
					else if (u == "KMX" || u == "KMY" || u == "KMZ") Scale(t, ++i, F * L);
					else if ((u == "INCLINED" && i + 1 < t.Length && !Is(t[i + 1], "REF") && !Is(t[i + 1], "REFJT")) || u == "REF") { for (int q = 1; q <= 3; q++) Scale(t, i + q, L); i += 3; }
				}
				break;
			case "JOINT LOAD":
				for (int i = 0; i + 1 < t.Length; i++)
				{
					string u = t[i].ToUpperInvariant();
					if (u == "FX" || u == "FY" || u == "FZ") Scale(t, ++i, F);
					else if (u == "MX" || u == "MY" || u == "MZ") Scale(t, ++i, F * L);
				}
				break;
			case "SUPPORT DISPLACEMENT LOAD":
				for (int i = 0; i + 1 < t.Length; i++) if (Is(t[i], "FX") || Is(t[i], "FY") || Is(t[i], "FZ")) Scale(t, ++i, L);
				break;
			case "MEMBER LOAD":
			{
				// type, direction, then: UNI w d1 d2 d3 / UMOM m d.. / CON p d.. / CMOM m d.. / TRAP w1 w2 d1 d2 / LIN w1 w2 w3
				string ty = t.Length > 0 ? t[0].ToUpperInvariant() : "";
				int loads = ty == "TRAP" ? 2 : ty == "LIN" ? 3 : 1;
				double load = ty == "UNI" || ty == "TRAP" || ty == "LIN" ? F / L : ty == "CMOM" ? F * L : F;   // UMOM: a moment per length
				for (int i = 2, n = 0; i < t.Length; i++, n++) Scale(t, i, n < loads ? load : L);
				break;
			}
		}
	}

	// an id list as STAAD writes one: numbers, "a TO b" (and "BY c"), group names; i stops at the first other token
	public List<int> IdList(string[] t, ref int i)
	{
		var o = new List<int>();
		while (i < t.Length)
		{
			List<int> g;
			if (t[i].StartsWith("_") && Groups != null && (Groups.TryGetValue(t[i], out g) || Groups.TryGetValue(t[i].ToUpperInvariant(), out g))) { o.AddRange(g); i++; continue; }
			int v, to, by;
			if (!int.TryParse(t[i], NumberStyles.None, Inv, out v)) break;
			i++;
			if (i + 1 < t.Length && Is(t[i], "TO") && int.TryParse(t[i + 1], NumberStyles.None, Inv, out to))
			{
				i += 2;
				by = 1;
				if (i + 1 < t.Length && Is(t[i], "BY") && int.TryParse(t[i + 1], NumberStyles.None, Inv, out by) && by > 0) i += 2;
				else by = 1;
				for (int r = v; r <= to; r += by) o.Add(r);
				continue;
			}
			o.Add(v);
		}
		return o;
	}

	bool AllIds(string[] t, int from)
	{
		int i = from;
		IdList(t, ref i);
		return i == t.Length;
	}

	static bool Number(string s, out double v) { return double.TryParse(s, NumberStyles.Float, Inv, out v); }

	// JOINT COORDINATES: the .anl reader's joints, exact; every command "id x y z"
	Dictionary<int, Node> JointsIn(AnlSection sec, List<StaadCommand> rest)
	{
		var anp = new AnlNodeParser(Path) { Quiet = true, Exact = new Dictionary<int, double[]>() };
		anp.ParseSection(sec);
		foreach (var c in rest)
		{
			int id;
			bool ok = c.Tokens.Length == 4 && int.TryParse(c.Tokens[0], NumberStyles.None, Inv, out id) && c.Tokens.Skip(1).All(t => { double q; return Number(t, out q); });
			if (!ok) { Unread.Add("JOINT COORDINATES: " + c.Text); continue; }
			id = int.Parse(c.Tokens[0], Inv);
			double[] p;
			if (!anp.Exact.TryGetValue(id, out p)) { Unread.Add("JOINT COORDINATES: " + c.Text + " (across lines)"); continue; }
			if (Joints.ContainsKey(id)) { Unread.Add("JOINT COORDINATES: " + c.Text + " (joint " + id.ToString(Inv) + " again)"); continue; }
			if (kL != 1) p = new[] { Round(p[0] * kL, c.Tokens[1]), Round(p[1] * kL, c.Tokens[2]), Round(p[2] * kL, c.Tokens[3]) };
			Joints[id] = p;
			JointIds.Add(id);
		}
		var d = new Dictionary<int, Node>();
		foreach (var n in anp.Nodes) d[n.id] = n;
		return d;
	}

	// MEMBER INCIDENCES ("id i j") or ELEMENT INCIDENCES SHELL ("id j1 j2 j3 [j4]"): the .anl reader's incidences, each
	// command checked first (its joints defined)
	void Incidences(AnlSection sec, List<StaadCommand> rest, Dictionary<int, Node> nodes, bool members)
	{
		string name = sec.Name;
		bool ok = true;
		foreach (var c in rest)
		{
			int n = c.Tokens.Length, v;
			bool good = members ? n == 3 : n == 4 || n == 5;
			var ids = new List<int>();
			for (int k = 0; good && k < n; k++) { good = int.TryParse(c.Tokens[k], NumberStyles.None, Inv, out v); ids.Add(v); }
			if (good && (nodes == null || ids.Skip(1).Any(j => !nodes.ContainsKey(j)))) { Unread.Add(name + ": " + c.Text + " (a joint not defined)"); ok = false; continue; }
			if (!good) { Unread.Add(name + ": " + c.Text); ok = false; }
		}
		if (!ok) return;
		var geo = new AnlGeomParser(Path) { Quiet = true };
		if (members)
		{
			geo.ParseMemberSection(sec, nodes, new Dictionary<int, float[]>());
			foreach (var m in geo.Members) Members.Add(new[] { m.id, m.n[0].id, m.n[1].id });
		}
		else
		{
			var t = new Dictionary<int, float>();
			foreach (var kv in Thickness) t[kv.Key] = (float)kv.Value;
			geo.ParseElementSection(sec, nodes, t);
			foreach (var e in geo.Elements)
			{
				var p = new List<int> { e.id };
				for (int k = 0; k < e.nNodes; k++) p.Add(e.n[k].id);
				Plates.Add(p.ToArray());
			}
		}
	}

	void IdLines(string section, List<StaadCommand> rest, List<int> into)
	{
		foreach (var c in rest)
		{
			int i = 0;
			var ids = IdList(c.Tokens, ref i);
			if (i != c.Tokens.Length || ids.Count == 0) { Unread.Add(section + ": " + c.Text); continue; }
			into.AddRange(ids);
		}
	}

	// "ids spec": the id list, then the rest
	void Specs(string section, List<StaadCommand> rest, List<StaadSpec> into)
	{
		foreach (var c in rest)
		{
			int i = 0;
			var ids = IdList(c.Tokens, ref i);
			if (ids.Count == 0 || i == c.Tokens.Length) { Unread.Add(section + ": " + c.Text); continue; }
			var sp = new StaadSpec { Ids = ids, Spec = c.Tokens.Skip(i).ToArray(), Text = c.Text, Comments = c.Comments };
			ToBase(section, sp.Spec);
			into.Add(sp);
		}
	}

	// CONSTANTS: "<spec> MEMB <ids>" or "<spec> ALL"
	void ConstantsIn(List<StaadCommand> rest)
	{
		foreach (var c in rest)
		{
			var t = c.Tokens;
			int k = Array.FindIndex(t, x => Is(x, "MEMB") || Is(x, "MEMBER") || Is(x, "ALL"));
			if (k < 1) { Unread.Add("CONSTANTS: " + c.Text); continue; }
			var sp = new StaadSpec { Spec = t.Take(k).ToArray(), Text = c.Text, Comments = c.Comments };
			ToBase("CONSTANTS", sp.Spec);
			if (Is(t[k], "ALL")) { sp.All = true; if (k != t.Length - 1) { Unread.Add("CONSTANTS: " + c.Text); continue; } }
			else
			{
				int i = k + 1;
				sp.Ids = IdList(t, ref i);
				if (i != t.Length || sp.Ids.Count == 0) { Unread.Add("CONSTANTS: " + c.Text); continue; }
			}
			Constants.Add(sp);
		}
	}

	// an envelope's TYPE by its first letters (TR.40: STRES, SERVI, COLU, CONN), the whole word; another as written
	public static string EnvelopeType(string t)
	{
		string u = (t ?? "").ToUpperInvariant();
		foreach (string w in new[] { "STRESS", "STRENGTH", "SERVICEABILITY", "COLUMN", "CONNECTION" })
			if (u.Length >= 4 && w.StartsWith(u, StringComparison.Ordinal) && !(u == "STRE")) return w;
		return u;
	}

	// "<load list> ENVELOPE i [TYPE t]" (ENV, TYP: STAAD reads the first letters)
	void EnvelopesIn(List<StaadCommand> rest)
	{
		foreach (var c in rest)
		{
			var t = c.Tokens;
			int i = 0;
			var ids = IdList(t, ref i);
			int n;
			if (ids.Count == 0 || i + 1 >= t.Length || !t[i].StartsWith("ENV", StringComparison.OrdinalIgnoreCase) || !int.TryParse(t[i + 1], NumberStyles.None, Inv, out n))
			{ Unread.Add("DEFINE ENVELOPE: " + c.Text); continue; }
			var e = new StaadEnvelope { Number = n, Text = c.Text };
			e.Loads.AddRange(ids);
			i += 2;
			if (i + 1 < t.Length && t[i].StartsWith("TYP", StringComparison.OrdinalIgnoreCase)) { e.Type = EnvelopeType(t[i + 1]); i += 2; }
			if (i != t.Length) { Unread.Add("DEFINE ENVELOPE: " + c.Text); continue; }
			Envelopes.Add(e);
		}
	}

	void MaterialsIn(List<StaadCommand> rest)
	{
		StaadMaterial m = null;
		foreach (var c in rest)
		{
			var t = c.Tokens;
			double v;
			if (Is(t[0], "ISOTROPIC") && t.Length == 2) { m = new StaadMaterial { Name = t[1], Converted = kL != 1 || kF != 1 }; Materials.Add(m); continue; }
			if (m == null) { Unread.Add("DEFINE MATERIAL: " + c.Text); continue; }
			// a line written twice with the same content is taken once (Repeated); one that says something else the
			// second time is not read, and says why
			string why = "not a line of a material that is read (E, POISSON, G, DENSITY, ALPHA, DAMP, TYPE, STRENGTH)";
			if (t.Length == 2 && Number(t[1], out v) && new[] { "E", "POISSON", "G", "DENSITY", "ALPHA", "DAMP" }.Any(x => Is(t[0], x)))
			{
				double val = Round(v * MaterialFactor(t[0]), t[1]), had;
				if (!m.Values.TryGetValue(t[0], out had)) { m.Values[t[0]] = val; continue; }
				if (had == val) { Repeated.Add("material " + m.Name + ": " + c.Text + " twice, taken once"); continue; }
				why = "a second " + t[0].ToUpperInvariant() + " in this material: the first says " + had.ToString("R", Inv);
			}
			else if (t.Length == 2 && Is(t[0], "TYPE"))
			{
				if (m.Type == null) { m.Type = t[1]; continue; }
				if (Is(m.Type, t[1])) { Repeated.Add("material " + m.Name + ": " + c.Text + " twice, taken once"); continue; }
				why = "a second TYPE in this material: the first says " + m.Type;
			}
			else if (Is(t[0], "STRENGTH") && t.Length % 2 == 1)
			{
				bool ok = true, again = t.Length > 1;
				var got = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase);
				for (int k = 1; k + 1 < t.Length; k += 2)
				{
					if (!Number(t[k + 1], out v) || got.ContainsKey(t[k])) { ok = false; break; }
					got[t[k]] = Is(t[k], "RY") || Is(t[k], "RT") ? v : Round(v * kF / (kL * kL), t[k + 1]);   // a stress; RY RT ratios
				}
				double was;
				foreach (var kv in got) if (!m.Strength.TryGetValue(kv.Key, out was) || was != kv.Value) again = false;
				if (ok && again) { Repeated.Add("material " + m.Name + ": " + c.Text + " twice, taken once"); continue; }
				if (ok && !got.Keys.Any(k => m.Strength.ContainsKey(k))) { foreach (var kv in got) m.Strength[kv.Key] = kv.Value; continue; }
				why = ok ? "a strength given a second time in this material, with another value" : "its numbers are not read";
			}
			Unread.Add("DEFINE MATERIAL " + m.Name + ": " + c.Text + " (" + why + ")");
		}
	}

	// LOAD R1 LOADTYPE Dead TITLE DEAD; LOAD 1 LOADTYPE ... TITLE ...; LOAD COMBINATION [SRSS | ABS] n name (its factor lines
	// in the same section)
	StaadLoad LoadIn(StaadCommand head, List<StaadCommand> rest, bool reference, bool afterAnalysis)
	{
		var t = head.Tokens;
		var l = new StaadLoad { Text = head.Text };
		int k = 1;
		if (t.Length > 1 && (Is(t[1], "COMBINATION") || Is(t[1], "COMB")))
		{
			l.Kind = "combination";
			k = 2;
			if (k < t.Length && (Is(t[k], "SRSS") || Is(t[k], "ABS"))) l.Method = t[k++].ToUpperInvariant();
			int n;
			if (reference || k >= t.Length || !int.TryParse(t[k], NumberStyles.None, Inv, out n)) { Unread.Add(head.Text); foreach (var c in rest) Unread.Add(head.Text + ": " + c.Text); return null; }
			l.Id = t[k];
			l.Title = string.Join(" ", t.Skip(k + 1).ToArray());
			var b = new StaadBlock { Name = "COMBINATION" };
			// its factor lines ("1 1.2 2 1.6"); a command after them (PRINT ..., not a .std section of its own) is output after
			// the analysis, else not read
			foreach (var c in rest)
			{
				int first;
				if (int.TryParse(c.Tokens[0], NumberStyles.None, Inv, out first)) b.Lines.Add(new StaadSpec { Spec = c.Tokens, Text = c.Text, Comments = c.Comments });
				else if (afterAnalysis) Output.Add(c.Text);
				else Unread.Add(head.Text + ": " + c.Text);
			}
			l.Blocks.Add(b);
			Loads.Add(l);
			return null;
		}
		int num;
		bool refId = t.Length > 1 && t[1].Length > 1 && (t[1][0] == 'R' || t[1][0] == 'r') && int.TryParse(t[1].Substring(1), NumberStyles.None, Inv, out num);
		bool primary = t.Length > 1 && int.TryParse(t[1], NumberStyles.None, Inv, out num);
		if ((reference && !refId) || (!reference && !primary)) { Unread.Add(head.Text); foreach (var c in rest) Unread.Add(head.Text + ": " + c.Text); return null; }
		l.Kind = reference ? "reference" : "primary";
		l.Id = t[1];
		// LOADTYPE's words up to TITLE; TITLE's text as written (its spaces kept)
		int lt = Array.FindIndex(t, x => Is(x, "LOADTYPE")), ti = Array.FindIndex(t, x => Is(x, "TITLE"));
		if (lt == 2) l.LoadType = string.Join(" ", t.Skip(3).Take((ti < 0 ? t.Length : ti) - 3).ToArray());
		if (ti >= 2)
		{
			int at = head.Text.IndexOf(" TITLE ", StringComparison.OrdinalIgnoreCase);
			l.Title = at < 0 ? "" : head.Text.Substring(at + 7).Trim();
		}
		// the older form, a title with no TITLE (LOAD 1 DEAD LOAD)
		if (lt < 0 && ti < 0 && t.Length > 2)
		{
			int at = head.Text.IndexOf(t[1], head.Text.IndexOf(t[0], StringComparison.OrdinalIgnoreCase) + t[0].Length, StringComparison.OrdinalIgnoreCase);
			l.Title = head.Text.Substring(at + t[1].Length).Trim();
		}
		if ((lt >= 0 && lt != 2) || (ti >= 0 && ti < 2) || (lt < 0 && ti > 2)) Unread.Add(head.Text);
		// REPEAT LOAD and its factor lines ("1 1.0 2 1.0"): the loads of earlier primary loads, scaled
		for (int r = 0; r < rest.Count; r++)
		{
			var c = rest[r];
			if (c.Tokens.Length >= 2 && Is(c.Tokens[0], "REPEAT") && Is(c.Tokens[1], "LOAD"))
			{
				var b = new StaadBlock { Name = "REPEAT LOAD" };
				if (c.Tokens.Length > 2) b.Lines.Add(new StaadSpec { Spec = c.Tokens.Skip(2).ToArray(), Text = c.Text, Comments = c.Comments });
				while (r + 1 < rest.Count && rest[r + 1].Tokens.All(x => { double q; return Number(x, out q); }))
				{
					r++;
					b.Lines.Add(new StaadSpec { Spec = rest[r].Tokens, Text = rest[r].Text, Comments = rest[r].Comments });
				}
				l.Blocks.Add(b);
				continue;
			}
			Unread.Add(head.Text + ": " + c.Text);
		}
		Loads.Add(l);
		return l;
	}

	void BlockIn(string name, StaadCommand head, List<StaadCommand> rest, StaadLoad load)
	{
		if (load == null) { Unread.Add(head.Text + " (not in a load)"); foreach (var c in rest) Unread.Add(name + ": " + c.Text); return; }
		var b = new StaadBlock { Name = name };
		int words = name.Split(' ').Length;
		b.Head = head.Tokens.Skip(words).ToArray();
		if (name == "SELFWEIGHT") { foreach (var c in rest) Unread.Add(name + ": " + c.Text); }
		else if (name == "REFERENCE LOAD") { foreach (var c in rest) b.Lines.Add(new StaadSpec { Spec = c.Tokens, Text = c.Text, Comments = c.Comments }); }
		else
		{
			if (b.Head.Length > 0) Unread.Add(head.Text);
			Specs(name, rest, b.Lines);
		}
		load.Blocks.Add(b);
	}
}

public static class FirstBytes
{
	public static void Write(string inputFile, string outputFile, long byteCount)
	{
		using (var inStream = File.OpenRead(inputFile))
		using (var outStream = File.Create(outputFile))
		{
			var buffer = new byte[81920];
			long remaining = byteCount;
			while (remaining > 0)
			{
				int read = inStream.Read(buffer, 0, (int)Math.Min(buffer.Length, remaining));
				if (read == 0) break;
				outStream.Write(buffer, 0, read);
				remaining -= read;
			}
		}
	}
}
