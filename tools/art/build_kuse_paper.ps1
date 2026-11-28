# Run with Windows PowerShell: powershell -File tools/art/build_kuse_paper.ps1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$source = Join-Path $repo 'art/turnarounds/kuse_ritsu_casual_turnaround.png'
$output = Join-Path $repo 'art/render/kuse_paper.png'
[void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($output))

$code = @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;

public static class KusePaper {
    const int FrameWidth = 480;
    const int FrameHeight = 976;
    const int Head = 12;
    const int Feet = 961;
    static readonly int[] Anchors = {344, 1008, 1704};
    static readonly string[] Views = {"front", "profile", "back"};

    public static void Build(string source, string output) {
        using (var src = new Bitmap(source))
        using (var atlas = new Bitmap(FrameWidth * Anchors.Length, FrameHeight, PixelFormat.Format32bppArgb))
        using (var graphics = Graphics.FromImage(atlas)) {
            if (src.Width != 2048 || src.Height != 1024)
                throw new ArgumentException("Unexpected turnaround dimensions");
            graphics.CompositingMode = CompositingMode.SourceCopy;
            graphics.InterpolationMode = InterpolationMode.HighQualityBicubic;
            graphics.PixelOffsetMode = PixelOffsetMode.Half;
            for (int frame = 0; frame < Anchors.Length; frame++) {
                int left = Anchors[frame] - FrameWidth / 2;
                using (var matte = new Bitmap(FrameWidth, src.Height, PixelFormat.Format32bppArgb)) {
                    int top = src.Height;
                    int bottom = -1;
                    var pixels = new Color[FrameWidth, src.Height];
                    for (int y = 0; y < src.Height; y++)
                        for (int x = 0; x < FrameWidth; x++)
                            pixels[x, y] = src.GetPixel(left + x, y);
                    for (int y = 0; y < src.Height; y++) {
                        for (int x = 0; x < FrameWidth; x++) {
                            Color sample = pixels[x, y];
                            int deficit = Deficit(sample);
                            if (deficit <= 6) continue;
                            Color color = UnmatteEdge(pixels, x, y, sample, deficit);
                            matte.SetPixel(x, y, color);
                            if (deficit >= 30) {
                                top = Math.Min(top, y);
                                bottom = Math.Max(bottom, y);
                            }
                        }
                    }
                    if (bottom <= top) throw new ArgumentException("Missing character silhouette");
                    // Keep the anti-aliased fringe outside the registration lines.
                    int sourceHeight = bottom - top + 1;
                    double scale = (Feet - Head + 1) / (double)sourceHeight;
                    const int fringe = 4;
                    int targetFringe = (int)Math.Round(fringe * scale);
                    var destination = new Rectangle(frame * FrameWidth, Head - targetFringe,
                        FrameWidth, Feet - Head + 1 + 2 * targetFringe);
                    graphics.DrawImage(matte, destination, 0, top - fringe, FrameWidth,
                        sourceHeight + 2 * fringe, GraphicsUnit.Pixel);
                    Console.WriteLine("{0}: source x=[{1},{2}], strong y={3}..{4}, output registration y={5}..{6}, anchor x={7}",
                        Views[frame], left, left + FrameWidth - 1, top, bottom, Head, Feet, FrameWidth / 2);
                }
            }
            for (int frame = 0; frame < Anchors.Length; frame++) {
                int top = FrameHeight;
                int bottom = -1;
                for (int y = 0; y < FrameHeight; y++)
                    for (int x = frame * FrameWidth; x < (frame + 1) * FrameWidth; x++)
                        if (atlas.GetPixel(x, y).A >= 16) {
                            top = Math.Min(top, y);
                            bottom = Math.Max(bottom, y);
                        }
                Console.WriteLine("{0}: visible y={1}..{2}, height={3} px (alpha >= 16)",
                    Views[frame], top, bottom, bottom - top + 1);
            }
            atlas.Save(output, ImageFormat.Png);
        }
    }

    static int Deficit(Color sample) {
        return 255 - Math.Min(sample.R, Math.Min(sample.G, sample.B));
    }

    static Color UnmatteEdge(Color[,] pixels, int x, int y, Color sample, int deficit) {
        bool touchesWhite = false;
        for (int dy = -1; dy <= 1; dy++)
            for (int dx = -1; dx <= 1; dx++)
                if (InFrame(pixels, x + dx, y + dy) && Deficit(pixels[x + dx, y + dy]) <= 6)
                    touchesWhite = true;
        if (!touchesWhite) return sample;

        // The edge artwork was blended onto white. Estimate opacity from nearby
        // colour of the same hue, then undo that white blend before exporting.
        double bestScore = 0.0;
        int foreground = deficit;
        for (int dy = -3; dy <= 3; dy++) {
            for (int dx = -3; dx <= 3; dx++) {
                if (!InFrame(pixels, x + dx, y + dy)) continue;
                Color neighbor = pixels[x + dx, y + dy];
                int strength = Deficit(neighbor);
                if (strength <= deficit) continue;
                double hueError = Math.Abs((255.0 - sample.R) / deficit - (255.0 - neighbor.R) / strength)
                                + Math.Abs((255.0 - sample.G) / deficit - (255.0 - neighbor.G) / strength)
                                + Math.Abs((255.0 - sample.B) / deficit - (255.0 - neighbor.B) / strength);
                if (hueError > 0.36) continue;
                double score = (strength - deficit) / (1.0 + hueError * 3 + 0.24 * (dx * dx + dy * dy));
                if (score > bestScore) {
                    bestScore = score;
                    foreground = strength;
                }
            }
        }
        if (foreground == deficit && deficit < 24) foreground = 24;
        double alpha = deficit / (double)foreground;
        return Color.FromArgb((int)Math.Round(255 * alpha),
            (int)Math.Round(255 - (255 - sample.R) / alpha),
            (int)Math.Round(255 - (255 - sample.G) / alpha),
            (int)Math.Round(255 - (255 - sample.B) / alpha));
    }

    static bool InFrame(Color[,] pixels, int x, int y) {
        return x >= 0 && x < pixels.GetLength(0) && y >= 0 && y < pixels.GetLength(1);
    }
}
'@

$references = @(
    [Drawing.Bitmap].Assembly.Location
    [Drawing.Color].Assembly.Location
    [ComponentModel.Component].Assembly.Location
) | Select-Object -Unique
Add-Type -TypeDefinition $code -ReferencedAssemblies $references
[KusePaper]::Build($source, $output)
