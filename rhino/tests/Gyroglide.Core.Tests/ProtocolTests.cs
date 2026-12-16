using System.Text;
using Gyroglide.Core;
using Xunit;

namespace Gyroglide.Core.Tests
{
    public class ProtocolTests
    {
        private static WireFrame? Parse(string text) => Protocol.Parse(Encoding.UTF8.GetBytes(text));

        [Fact]
        public void V1FrameParsesToWireCounts()
        {
            var f = Parse("{\"magic\":\"GYROGLIDE\",\"version\":1,\"sequence\":7,\"source\":\"iphone\",\"rx\":10,\"ry\":-20,\"rz\":0,\"x\":1,\"y\":2,\"z\":3,\"buttons\":0}");
            Assert.Equal(new WireFrame(10, -20, 0, 1, 2, 3, 0), f);
        }

        [Fact]
        public void MissingAxesReadAsZero()
        {
            Assert.Equal(new WireFrame(5, 0, 0, 0, 0, 0, 0), Parse("{\"version\":1,\"rx\":5}"));
        }

        [Fact]
        public void V0FrameIsRefused()
        {
            Assert.Null(Parse("{\"version\":0,\"rx\":120,\"ry\":-40,\"rz\":12}"));
        }

        [Fact]
        public void UnreadableVersionIsRefused()
        {
            Assert.Null(Parse("{\"version\":\"one\",\"rx\":1}"));
        }

        [Theory]
        [InlineData("{\"version\":1,\"rx\":NaN}")]
        [InlineData("{\"version\":1,\"rx\":\"5\"}")]
        [InlineData("{\"version\":1,\"rx\":null}")]
        [InlineData("{\"version\":1,\"rx\":[1]}")]
        public void NonNumericAxesAreRefused(string text)
        {
            Assert.Null(Parse(text));
        }

        [Theory]
        [InlineData("")]
        [InlineData("hello")]
        [InlineData("1,2,3")]
        [InlineData("[1,2,3]")]
        [InlineData("42")]
        [InlineData("\"text\"")]
        [InlineData("null")]
        [InlineData("{\"rx\":1")]
        [InlineData("{\"a\":{\"b\":{\"c\":{\"d\":{\"e\":1}}}}}")]
        public void GarbageIsRefused(string text)
        {
            Assert.Null(Parse(text));
        }

        [Fact]
        public void AxesAreClamped()
        {
            Assert.Equal(new WireFrame(350, -350, 0, 0, 0, 0, 0), Parse("{\"rx\":9999,\"ry\":-9999}"));
        }

        [Fact]
        public void WireUnits()
        {
            Assert.Equal(new Velocity(20, 0, 0, 0.5, 0, 1), Velocity.FromWire(new WireFrame(10, 0, 0, 50, 0, 100, 0)));
        }

        [Fact]
        public void ButtonsAreReadFromAV1Frame()
        {
            Assert.Equal(1, Parse("{\"version\":1,\"rx\":0,\"buttons\":1}")?.Buttons);
        }

        [Theory]
        [InlineData("{\"version\":1}")]
        [InlineData("{\"buttons\":-1}")]
        [InlineData("{\"buttons\":\"1\"}")]
        [InlineData("{\"buttons\":true}")]
        [InlineData("{\"buttons\":1.5}")]
        public void MissingOrInvalidButtonsReadAsNone(string text)
        {
            Assert.Equal(0, Parse(text)?.Buttons);
        }

        [Fact]
        public void FitAllRunsOncePerRisingEdge()
        {
            Assert.True(Protocol.Rose(0, 1, Protocol.ButtonFitAll));
            Assert.False(Protocol.Rose(1, 1, Protocol.ButtonFitAll));
            Assert.False(Protocol.Rose(1, 0, Protocol.ButtonFitAll));
            Assert.False(Protocol.Rose(0, 2, Protocol.ButtonFitAll));
        }
    }

    public class TimingTests
    {
        [Fact]
        public void StreamGoesStaleAfter150Ms()
        {
            Assert.False(Timing.IsStale(10.0, 10.1));
            Assert.True(Timing.IsStale(10.0, 10.2));
            Assert.True(Timing.IsStale(null, 10.0));
        }

        [Fact]
        public void StreamKeepsTheReceiverAwakeFor2SecondsAfterTheLastFrame()
        {
            Assert.True(Timing.KeepsAwake(10.0, 10.0));
            Assert.True(Timing.KeepsAwake(10.0, 12.0));
            Assert.False(Timing.KeepsAwake(10.0, 12.1));
            Assert.False(Timing.KeepsAwake(null, 10.0));
        }

        [Fact]
        public void LateTickIsCapped()
        {
            Assert.Equal(Timing.MaxTickSeconds, Timing.Elapsed(10.0, 11.0));
            Assert.Equal(0.0, Timing.Elapsed(10.0, 9.0));
            Assert.Equal(Timing.TickSeconds, Timing.Elapsed(null, 10.0));
        }
    }
}
