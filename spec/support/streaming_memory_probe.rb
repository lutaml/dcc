# frozen_string_literal: true

# Memory probe for `Dcc::Streaming`. Run as a child process by
# `spec/dcc/streaming_spec.rb` so the suite's loaded state and RSpec's
# per-example retention cannot pollute the measurement. Prints one JSON
# object on stdout.
#
# It streams a document of uniformly sized items and samples the retained
# heap in two windows of consecutive items, one early and one late. A
# reader that streams shows no growth between the windows; one that hoards
# models, DOM nodes or fragment strings shows growth proportional to the
# items it has seen.
#
# Every sample is taken inside the block, while the yielded item is still
# live, so each carries exactly one item's worth of objects. That is
# deliberate: the same bias sits in both windows and cancels out of the
# comparison, and the resulting non-zero counts double as evidence the
# probe is measuring something at all.
#
# Each window reports the minimum of its samples rather than a single
# reading. Ruby's GC scans the machine stack and registers conservatively,
# and on Windows a stale word there can keep the previous item (and its DOM
# node) alive through one GC, which made single-sample counts read 2 where
# Linux and macOS read 1. Such a stale reference is transient and bounded;
# it does not survive every sample of a window. A real leak is the
# opposite: it is present in every late sample and grows with the stream,
# so the minimum keeps it in full.
#
# Pass `leak` as the first argument to run a consumer that hoards every
# yielded item. The spec uses it to prove the gate still fails on a leak.

require "objspace"
require "stringio"
require "json"
require "dcc"

PAD = ("z" * 4000).freeze
TOTAL = 200
WINDOW = 5
EARLY = (20...(20 + WINDOW))
LATE = ((TOTAL - WINDOW + 1)..TOTAL)

def document
  body = (1..TOTAL).map do |i|
    %(<dcc:item id="i#{i}"><dcc:model>#{PAD}#{i}</dcc:model></dcc:item>)
  end.join
  root = %(xmlns:dcc="https://ptb.de/dcc" schemaVersion="3.3.0")
  %(<dcc:d #{root}>#{body}</dcc:d>)
end

# The parsed DOM node class depends on the lutaml-model line: current lines
# parse fragments into Lutaml::Xml::Element, older ones into Moxml::Element.
DOM_NODE_CLASSES = [
  (Lutaml::Xml::Element if defined?(Lutaml::Xml::Element)),
  (Moxml::Element if defined?(Moxml::Element)),
].compact.freeze

def dom_nodes
  DOM_NODE_CLASSES.sum { |klass| ObjectSpace.each_object(klass).count }
end

# A full, immediately swept collection with compaction off, so no sample
# depends on where a lazy sweep or a compaction happened to stop.
def collect
  GC.auto_compact = false if GC.respond_to?(:auto_compact=)
  2.times { GC.start(full_mark: true, immediate_sweep: true) }
end

def sample
  collect
  [ObjectSpace.memsize_of_all,
   ObjectSpace.each_object(Dcc::V3::Item).count,
   dom_nodes]
end

# Per metric, the smallest reading in the window.
def window_min(samples)
  samples.transpose.map(&:min)
end

leak = ARGV.first == "leak"
hoard = []
early = []
late = []
seen = 0
Dcc::Streaming.each_item(StringIO.new(document)) do |item|
  seen += 1
  hoard << item if leak
  early << sample if EARLY.cover?(seen)
  late << sample if LATE.cover?(seen)
end

first = window_min(early)
last = window_min(late)
streamed = LATE.first - EARLY.last
streamed_kb = (streamed * PAD.bytesize) / 1024.0

# Not an example group — this is a standalone program whose entire contract
# is printing the measurement to stdout for the parent process to parse.
# rubocop:disable-next RSpec/Output
puts({
  yielded: seen,
  hoarded: hoard.size,
  streamed: streamed,
  heap_growth_kb: ((last[0] - first[0]) / 1024.0).round,
  budget_kb: (streamed_kb * 0.1).round,
  items_first: first[1],
  items_last: last[1],
  elements_first: first[2],
  elements_last: last[2],
}.to_json)
