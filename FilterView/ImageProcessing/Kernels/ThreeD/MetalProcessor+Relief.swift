//
//  MetalProcessor+Relief.swift
//  FilterView
//
//  Created by Claude/Stuart Rankin on 12/13/26.
//
//  Copyright 2026 Stuart Rankin
//
//  Licensed under the Apache License, Version 2.0 (the "License");
//  you may not use this file except in compliance with the License.
//  You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
//  Unless required by applicable law or agreed to in writing, software
//  distributed under the License is distributed on an "AS IS" BASIS,
//  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
//  See the License for the specific language governing permissions and
//  limitations under the License.
//

import Foundation
import CoreGraphics
import Metal
import simd

extension MetalProcessor
{
    /// Samples per pixel when drawing, for smooth edges. Every Metal device supports four.
    private static var ReliefSampleCount: Int { 4 }
    /// Width and height of the shadow map.
    private static var ReliefShadowSize: Int { 2048 }

    /// Draws a picture as a grid of lit shapes, one for each cell, raised according to its color.
    /// - Parameter Input: The picture.
    /// - Parameter Settings: The shape, grid, color, and camera settings.
    /// - Returns: The scene seen from the camera, at the settings' `Viewport` size, or the size of `Input` if there is none.
    /// - Throws: `FilterException` if Metal is unavailable or cannot draw the scene.
    func RenderRelief(_ Input: CGImage, Settings: ReliefSettings) async throws -> CGImage
    {
        let Scene = try await PrepareRelief(Input, Columns: Settings.Columns)
        return try await DrawRelief(Scene, Settings: Settings, Width: Settings.Viewport?.Width ?? Input.width,
                                    Height: Settings.Viewport?.Height ?? Input.height)
    }

    /// Reduces a picture to its cells.
    func PrepareRelief(_ Input: CGImage, Columns: Int) async throws -> ReliefScene
    {
        guard let Device = Device,
              let Queue = Queue else
        {
            throw FilterException(Message: "Metal is not available")
        }
        let State = try ReliefState()
        let Grid = ReliefGrid(Columns: Columns, Width: Input.width, Height: Input.height)
        let Source = try MakeSourceTexture(From: Input)

        // The source with smaller copies of itself, so that a few samples of a large cell average all of it.
        let MipDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: Source.width,
                                                                     height: Source.height, mipmapped: true)
        MipDescriptor.usage = [.shaderRead]
        MipDescriptor.storageMode = .private
        let CellDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: Grid.Columns,
                                                                      height: Grid.Rows, mipmapped: false)
        CellDescriptor.usage = [.shaderRead, .shaderWrite]
        // Shared, so that the tour can read the colors.
        CellDescriptor.storageMode = .shared

        guard let Mipped = Device.makeTexture(descriptor: MipDescriptor),
              let Cells = Device.makeTexture(descriptor: CellDescriptor),
              let Buffer = Queue.makeCommandBuffer(),
              let Blit = Buffer.makeBlitCommandEncoder() else
        {
            throw FilterException(Message: "Metal setup failed")
        }

        Blit.copy(from: Source, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                  sourceSize: MTLSize(width: Source.width, height: Source.height, depth: 1),
                  to: Mipped, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0))
        if Mipped.mipmapLevelCount > 1
        {
            Blit.generateMipmaps(for: Mipped)
        }
        Blit.endEncoding()

        // Reduce the picture to one pixel for each cell.
        guard let Compute = Buffer.makeComputeCommandEncoder() else
        {
            throw FilterException(Message: "Metal setup failed")
        }
        Compute.setComputePipelineState(State.Cells)
        Compute.setTexture(Mipped, index: 0)
        Compute.setTexture(Cells, index: 1)
        Compute.dispatchThreads(MTLSize(width: Grid.Columns, height: Grid.Rows, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: State.Cells.threadExecutionWidth, height: 1, depth: 1))
        Compute.endEncoding()
        try await Finish(Buffer)
        return ReliefScene(Grid: Grid, Cells: Cells, Width: Input.width, Height: Input.height)
    }

    /// Draws prepared cells.
    /// - Parameter Scene: The cells.
    /// - Parameter Settings: The shape, color, and camera settings. Its `Flight`, if any, is drawn from instead of its camera.
    /// - Parameter Width: Width of the picture to make, in pixels.
    /// - Parameter Height: Height of the picture to make, in pixels.
    func DrawRelief(_ Scene: ReliefScene, Settings: ReliefSettings, Width: Int, Height: Int) async throws -> CGImage
    {
        let Targets = try MakeReliefTargets(Width: Width, Height: Height, Outputs: 1)
        try await DrawRelief(Scene, Settings: Settings, Targets: Targets, Output: Targets.Outputs[0])
        return try MakeImage(From: Targets.Outputs[0], Opaque: true)
    }

    /// Makes the textures to draw pictures of a size with.
    /// - Parameter Outputs: How many finished pictures to make room for.
    func MakeReliefTargets(Width: Int, Height: Int, Outputs: Int) throws -> ReliefTargets
    {
        guard let Device = Device else
        {
            throw FilterException(Message: "Metal is not available")
        }
        // The picture is drawn several times over per pixel and then averaged into an output.
        let OutputDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: Width,
                                                                        height: Height, mipmapped: false)
        OutputDescriptor.usage = [.renderTarget, .shaderRead]
        let SampledDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: Width,
                                                                         height: Height, mipmapped: false)
        SampledDescriptor.textureType = .type2DMultisample
        SampledDescriptor.sampleCount = MetalProcessor.ReliefSampleCount
        SampledDescriptor.usage = [.renderTarget]
        SampledDescriptor.storageMode = .private
        let DepthDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: Width,
                                                                       height: Height, mipmapped: false)
        DepthDescriptor.textureType = .type2DMultisample
        DepthDescriptor.sampleCount = MetalProcessor.ReliefSampleCount
        DepthDescriptor.usage = [.renderTarget]
        DepthDescriptor.storageMode = .private
        let ShadowDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float,
                                                                         width: MetalProcessor.ReliefShadowSize,
                                                                         height: MetalProcessor.ReliefShadowSize, mipmapped: false)
        ShadowDescriptor.usage = [.renderTarget, .shaderRead]
        ShadowDescriptor.storageMode = .private

        let Finished = (0 ..< Outputs).compactMap{_ in Device.makeTexture(descriptor: OutputDescriptor)}
        guard Finished.count == Outputs,
              let Sampled = Device.makeTexture(descriptor: SampledDescriptor),
              let Depth = Device.makeTexture(descriptor: DepthDescriptor),
              let ShadowMap = Device.makeTexture(descriptor: ShadowDescriptor) else
        {
            throw FilterException(Message: "Metal setup failed")
        }
        return ReliefTargets(Sampled: Sampled, Depth: Depth, ShadowMap: ShadowMap, Outputs: Finished, Width: Width, Height: Height)
    }

    /// Draws prepared cells into a texture, without reading it back.
    /// - Parameter Targets: Textures made by `MakeReliefTargets`, which set the size of the picture.
    /// - Parameter Output: One of the targets' outputs.
    func DrawRelief(_ Scene: ReliefScene, Settings: ReliefSettings, Targets: ReliefTargets, Output: MTLTexture) async throws
    {
        guard let Device = Device,
              let Queue = Queue else
        {
            throw FilterException(Message: "Metal is not available")
        }
        let State = try ReliefState()
        let Grid = Scene.Grid
        let Cells = Scene.Cells
        let Width = Targets.Width
        let Height = Targets.Height

        let DepthState = MTLDepthStencilDescriptor()
        DepthState.depthCompareFunction = .less
        DepthState.isDepthWriteEnabled = true

        let Shape = ReliefMesh.Make(Settings.Shape)
        func VertexBuffer(_ Vertices: [ReliefVertex]) -> MTLBuffer?
        {
            Vertices.isEmpty ? nil : Device.makeBuffer(bytes: Vertices, length: MemoryLayout<ReliefVertex>.stride * Vertices.count)
        }
        let Triangles = VertexBuffer(Shape.Triangles)
        let Lines = VertexBuffer(Shape.Lines)

        guard let Tester = Device.makeDepthStencilState(descriptor: DepthState),
              let Buffer = Queue.makeCommandBuffer() else
        {
            throw FilterException(Message: "Metal setup failed")
        }

        let Pass = MTLRenderPassDescriptor()
        Pass.colorAttachments[0].texture = Targets.Sampled
        Pass.colorAttachments[0].resolveTexture = Output
        Pass.colorAttachments[0].loadAction = .clear
        // The target stores sRGB, so the color to clear with is given in linear light.
        let Behind = MetalProcessor.LinearLight(Settings.Background)
        Pass.colorAttachments[0].clearColor = MTLClearColor(red: Double(Behind.x), green: Double(Behind.y), blue: Double(Behind.z),
                                                            alpha: 1)
        Pass.colorAttachments[0].storeAction = .multisampleResolve
        Pass.depthAttachment.texture = Targets.Depth
        Pass.depthAttachment.loadAction = .clear
        Pass.depthAttachment.clearDepth = 1
        Pass.depthAttachment.storeAction = .dontCare
        let ShadowMap = Targets.ShadowMap
        let Aspect = Float(Width) / Float(Height)
        let Viewpoint = Settings.Flight ?? Settings.Camera.Viewpoint(SceneSize: Grid.SceneSize, Aspect: Aspect)
        let Shadow = ReliefLight.ShadowProjection(SceneSize: Grid.SceneSize, Height: Settings.HeightAmount, Cell: Grid.CellSize)
        let Heard = Settings.Sound ?? SoundLevelStore.Shared.Current
        var Sound = simd_float4x4()
        for (Band, Level) in Heard.Bands.prefix(SoundLevels.BandCount).enumerated()
        {
            Sound[Band / 4][Band % 4] = Level
        }
        var Uniforms = ReliefUniforms(
            ViewProjection: Viewpoint.ViewProjection(Aspect: Aspect),
            Grid: SIMD4(Float(Grid.Columns), Float(Grid.Rows), Grid.CellSize, Settings.ShapeSize),
            Height: SIMD4(Settings.HeightAmount, Settings.HeightMode.ShaderCode, Settings.InvertHeight ? 1 : 0,
                          Settings.Shape.IsBar ? 1 : 0),
            Color: SIMD4(Settings.ColorMode.ShaderCode, Settings.Levels, Settings.Shape == .HuePointers ? 1 : 0,
                         Settings.Shape == .Squares || Settings.Shape == .FilledWireframe ? 1 : 0),
            Light: SIMD4(ReliefLight.Direction, Settings.Light),
            ShadowProjection: Shadow.Matrix,
            Camera: SIMD4(Viewpoint.Position, 1),
            Material: SIMD4(Settings.Metallic, Settings.Roughness, Settings.Shadows ? 1 : 0,
                            Shadow.Width / Float(MetalProcessor.ReliefShadowSize)),
            Background: SIMD4(Behind, 1),
            Sound: Sound,
            Loudness: SIMD4(Heard.Overall, 0, 0, 0))
        // How near everything is to the light. Lines are too thin to shade anything.
        let ShadowPass = MTLRenderPassDescriptor()
        ShadowPass.depthAttachment.texture = ShadowMap
        ShadowPass.depthAttachment.loadAction = .clear
        ShadowPass.depthAttachment.clearDepth = 1
        ShadowPass.depthAttachment.storeAction = .store
        guard let Caster = Buffer.makeRenderCommandEncoder(descriptor: ShadowPass) else
        {
            throw FilterException(Message: "Metal setup failed")
        }
        if Settings.Shadows,
           let Triangles
        {
            var FromLight = Uniforms
            FromLight.ViewProjection = Shadow.Matrix
            Caster.setRenderPipelineState(Settings.Shape.IsWireframe ? State.WireShadow : State.DrawShadow)
            Caster.setDepthStencilState(Tester)
            Caster.setVertexBuffer(Triangles, offset: 0, index: 0)
            Caster.setVertexBytes(&FromLight, length: MemoryLayout<ReliefUniforms>.stride, index: 1)
            Caster.setVertexTexture(Cells, index: 0)
            Caster.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: Shape.Triangles.count, instanceCount: Grid.Count)
        }
        Caster.endEncoding()

        guard let Encoder = Buffer.makeRenderCommandEncoder(descriptor: Pass) else
        {
            throw FilterException(Message: "Metal setup failed")
        }
        Encoder.setRenderPipelineState(Settings.Shape.IsWireframe ? State.Wire : State.Draw)
        Encoder.setDepthStencilState(Tester)
        Encoder.setVertexBytes(&Uniforms, length: MemoryLayout<ReliefUniforms>.stride, index: 1)
        Encoder.setVertexTexture(Cells, index: 0)
        Encoder.setFragmentBytes(&Uniforms, length: MemoryLayout<ReliefUniforms>.stride, index: 1)
        Encoder.setFragmentTexture(ShadowMap, index: 0)
        if let Triangles
        {
            Encoder.setVertexBuffer(Triangles, offset: 0, index: 0)
            Encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: Shape.Triangles.count, instanceCount: Grid.Count)
        }
        if let Lines
        {
            Encoder.setVertexBuffer(Lines, offset: 0, index: 0)
            Encoder.drawPrimitives(type: .line, vertexStart: 0, vertexCount: Shape.Lines.count, instanceCount: Grid.Count)
        }
        Encoder.endEncoding()

        try await Finish(Buffer)
    }

    /// Runs the commands and waits for them.
    private func Finish(_ Buffer: MTLCommandBuffer) async throws
    {
        await withCheckedContinuation
        {
            Continuation in
            Buffer.addCompletedHandler
            {
                _ in
                Continuation.resume()
            }
            Buffer.commit()
        }
        if let Failure = Buffer.error
        {
            throw FilterException(Message: "Metal could not draw the 3D picture: \(Failure.localizedDescription)")
        }
    }

    /// An sRGB color as amounts of light.
    private static func LinearLight(_ Color: SIMD3<Float>) -> SIMD3<Float>
    {
        func Convert(_ Value: Float) -> Float
        {
            Value <= 0.04045 ? Value / 12.92 : pow((Value + 0.055) / 1.055, 2.4)
        }
        return SIMD3(Convert(Color.x), Convert(Color.y), Convert(Color.z))
    }

    /// The compiled kernels for drawing in 3D, made on first use.
    private func ReliefState() throws -> ReliefPipelines
    {
        if let ReliefCache
        {
            return ReliefCache
        }
        guard let Device = Device,
              let Library = Device.makeDefaultLibrary(),
              let Reduce = Library.makeFunction(name: "ReliefCells"),
              let Vertex = Library.makeFunction(name: "ReliefVertexStage"),
              let WireVertex = Library.makeFunction(name: "ReliefWireVertexStage"),
              let Fragment = Library.makeFunction(name: "ReliefFragmentStage") else
        {
            throw FilterException(Message: "The 3D Metal functions are not available")
        }
        let Descriptor = MTLRenderPipelineDescriptor()
        Descriptor.vertexFunction = Vertex
        Descriptor.fragmentFunction = Fragment
        Descriptor.colorAttachments[0].pixelFormat = .rgba8Unorm_srgb
        Descriptor.depthAttachmentPixelFormat = .depth32Float
        Descriptor.rasterSampleCount = MetalProcessor.ReliefSampleCount
        let Draw = try Device.makeRenderPipelineState(descriptor: Descriptor)
        Descriptor.vertexFunction = WireVertex
        let Wire = try Device.makeRenderPipelineState(descriptor: Descriptor)

        // The shadow map takes depth only.
        let ShadowDescriptor = MTLRenderPipelineDescriptor()
        ShadowDescriptor.depthAttachmentPixelFormat = .depth32Float
        ShadowDescriptor.vertexFunction = Vertex
        let DrawShadow = try Device.makeRenderPipelineState(descriptor: ShadowDescriptor)
        ShadowDescriptor.vertexFunction = WireVertex
        let Made = ReliefPipelines(Cells: try Device.makeComputePipelineState(function: Reduce), Draw: Draw, Wire: Wire,
                                   DrawShadow: DrawShadow,
                                   WireShadow: try Device.makeRenderPipelineState(descriptor: ShadowDescriptor))
        ReliefCache = Made
        return Made
    }
}
