# SPFKMetadataXMP

[![Version](https://img.shields.io/github/v/tag/ryanfrancesconi/spfk-metadata-xmp)](https://github.com/ryanfrancesconi/spfk-metadata-xmp/tags)
[![Swift](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fryanfrancesconi%2Fspfk-metadata-xmp%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/ryanfrancesconi/spfk-metadata-xmp)
[![Platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fryanfrancesconi%2Fspfk-metadata-xmp%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/ryanfrancesconi/spfk-metadata-xmp)

Reads and writes [Adobe XMP](https://developer.adobe.com/xmp/docs/) in audio, video and DNG files,
using Adobe's XMP Toolkit, vendored as prebuilt `XMPCore` and `XMPFiles` binaries.

## Features

- Read Dynamic Media data: timecode, markers and frame rate
- Edit descriptive XMP fields in place with `XMPEdit`; only the properties an edit changed are
  written
- `XMPContainerPolicy` decides per container whether TagLib or the toolkit writes a shared field
- `VideoXMP` uses the same field set as
  [spfk-metadata-image](https://github.com/ryanfrancesconi/spfk-metadata-image)
- `StillImageXMP` saves a JPEG's, TIFF's, DNG's or HEIC's fields with the toolkit editing its
  packet, so the packet keeps every other property, and a changed field reaches the file's IIM and
  EXIF copies
- `TagContainerCheck` compares the copies of a value a file keeps in several containers (native
  tags, RIFF INFO, BEXT, iXML, XMP) and reports which agree, differ or are missing
- All toolkit calls in the process are serialized behind one lock

## Concurrency

Swift 6 language mode with strict concurrency checking. `XMP` is callable from any thread or task
and blocks while another toolkit call holds the lock. Two calls, such as a parse followed by a
write, are not atomic together, so a read-modify-write of one file needs serializing by the caller.

## About

[Spongefork](https://spongefork.com) is a small software studio in Portland, Oregon. Founded in [1999](https://spongefork.com/history/) by musician and developer [Ryan Francesconi](https://ryanfrancesconi.com/), Spongefork began as a live audio improvisation instrument of the same name. From 2026, it returns as a home for media tools and experiments for anyone curating collections of sound, photos or video. Alongside the apps, Spongefork shares open source components on [GitHub](https://github.com/ryanfrancesconi).
