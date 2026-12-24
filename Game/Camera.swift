#if os(iOS)
import UIKit
import PhotosUI
import AVFoundation
import Vision

extension GameController:PHPickerViewControllerDelegate {
    func chooseFace(camera:Bool) {
        guard presentedViewController==nil else{return}
        if camera {
            AVCaptureDevice.requestAccess(for:.video) { [weak self] allowed in
                DispatchQueue.main.async {
                    guard let self=self,self.level.game.b.screen == .studio else{return}
                    if !allowed {
                        self.level.game.portraitError="เปิดสิทธิ์กล้องในการตั้งค่า หรือแตะเลือกรูป"
                        return
                    }
                    let take=FaceCamera()
                    take.finished={ [weak self] img in self?.frameFace(img) }
                    take.modalPresentationStyle = .fullScreen
                    self.present(take,animated:true)
                }
            }
        } else {
            var config=PHPickerConfiguration()
            config.selectionLimit=1;config.filter = .images
            let sheet=PHPickerViewController(configuration:config)
            sheet.delegate=self
            present(sheet,animated:true)
        }
    }
    func picker(_ picker:PHPickerViewController,didFinishPicking results:[PHPickerResult]) {
        picker.dismiss(animated:true) { [weak self] in
            guard let item=results.first?.itemProvider else{return}
            item.loadObject(ofClass:UIImage.self) { [weak self] object,_ in
                DispatchQueue.main.async {self?.frameFace(object as? UIImage)}
            }
        }
    }
    func frameFace(_ image:UIImage?) {
        guard let img=image,img.size.width>0,img.size.height>0 else {
            level.game.portraitError="เปิดรูปไม่ได้ ลองเลือกรูปอื่น";return
        }
        let crop=FaceCrop()
        crop.image=img
        crop.commit={ [weak self] data in self?.level.game.changeFace(data) }
        crop.modalPresentationStyle = .fullScreen
        present(crop,animated:true)
    }
}

private class PortraitScreen:UIViewController {
    override var supportedInterfaceOrientations:UIInterfaceOrientationMask {.landscape}
    override var prefersStatusBarHidden:Bool {true}
    func action(_ title:String,_ primary:Bool,_ click:@escaping ()->Void)->UIButton {
        var config=UIButton.Configuration.filled()
        config.title=title;config.cornerStyle = .capsule
        config.baseBackgroundColor=primary ? .systemOrange:UIColor(white:0.25,alpha:0.94)
        let button=UIButton(configuration:config,primaryAction:UIAction {_ in click()})
        view.addSubview(button)
        return button
    }
    func cancel()->UIButton {action("ยกเลิก",false) { [weak self] in self?.dismiss(animated:true) }}
}
private final class FaceCamera:PortraitScreen,AVCapturePhotoCaptureDelegate {
    private let session=AVCaptureSession(),output=AVCapturePhotoOutput()
    private let captureQueue=DispatchQueue(label:"game.sweet.camera")
    private lazy var feed=AVCaptureVideoPreviewLayer(session:session)
    private lazy var back=cancel()
    private lazy var shutter=action("ถ่ายรูป",true) { [weak self] in self?.snap() }
    var finished:((UIImage?)->Void)?
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        feed.videoGravity = .resizeAspectFill
        view.layer.addSublayer(feed)
        _=back;shutter.isEnabled=false
        guard let device=AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:.front),
              let input=try? AVCaptureDeviceInput(device:device),session.canAddInput(input) else{return}
        session.beginConfiguration();session.sessionPreset = .photo
        session.addInput(input)
        guard session.canAddOutput(output) else {session.commitConfiguration();return}
        session.addOutput(output);session.commitConfiguration()
        shutter.isEnabled=true
    }
    override func viewDidAppear(_ animated:Bool) {
        super.viewDidAppear(animated)
        guard shutter.isEnabled else {complete(nil);return}
        captureQueue.async { [session] in session.startRunning() }
    }
    override func viewDidDisappear(_ animated:Bool) {
        super.viewDidDisappear(animated)
        captureQueue.async { [session] in session.stopRunning() }
    }
    private func orient(_ connection:AVCaptureConnection?) {
        guard let conn=connection else{return}
        let left:Bool
        if #available(iOS 26.0,*) {left=view.window?.windowScene?.effectiveGeometry.interfaceOrientation == .landscapeLeft}
        else {left=view.window?.windowScene?.interfaceOrientation == .landscapeLeft}
        if #available(iOS 17.0,*) {
            let angle:CGFloat=left ? 180:0
            if conn.isVideoRotationAngleSupported(angle) {conn.videoRotationAngle=angle}
        } else if conn.isVideoOrientationSupported {
            conn.videoOrientation=left ? .landscapeLeft:.landscapeRight
        }
        if conn.isVideoMirroringSupported {
            conn.automaticallyAdjustsVideoMirroring=false;conn.isVideoMirrored=true
        }
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        feed.frame=view.bounds;orient(feed.connection)
        back.frame=CGRect(x:view.safeAreaInsets.left+12,y:20,width:112,height:48)
        shutter.frame=CGRect(x:view.bounds.width-view.safeAreaInsets.right-144,y:view.bounds.midY-28,width:123,height:56)
    }
    private func snap() {
        guard session.isRunning else{return}
        shutter.isEnabled=false
        orient(output.connection(with:.video))
        output.capturePhoto(with:AVCapturePhotoSettings(),delegate:self)
    }
    func photoOutput(_ output:AVCapturePhotoOutput,didFinishProcessingPhoto photo:AVCapturePhoto,error:Error?) {
        let img=photo.fileDataRepresentation().flatMap{UIImage(data:$0)}
        DispatchQueue.main.async {self.complete(img)}
    }
    private func complete(_ image:UIImage?) {
        dismiss(animated:true) { [finished] in finished?(image) }
    }
}

// Vision suggests a framing only. The player can select any face, resize
// or reposition it, and must confirm the crop before any bytes are stored.
private final class FaceCrop:PortraitScreen,UIScrollViewDelegate {
    var image:UIImage!
    var commit:((Data)->Void)?
    private let scroll=UIScrollView(),picture=UIImageView(),titleLabel=UILabel()
    private lazy var back=cancel()
    private lazy var accept=action("ใช้ใบหน้านี้",true) { [weak self] in self?.saveCrop() }
    private var framed=false
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor=UIColor(red:0.065,green:0.095,blue:0.18,alpha:1)
        let ratio=min(1,1800/max(image.size.width,image.size.height))
        let size=CGSize(width:image.size.width*ratio,height:image.size.height*ratio)
        let format=UIGraphicsImageRendererFormat();format.scale=1
        image=UIGraphicsImageRenderer(size:size,format:format).image{_ in image.draw(in:CGRect(origin:.zero,size:size))}
        picture.image=image;picture.frame=CGRect(origin:.zero,size:size)
        scroll.delegate=self;scroll.bounces=false;scroll.bouncesZoom=false
        scroll.showsVerticalScrollIndicator=false;scroll.showsHorizontalScrollIndicator=false
        scroll.layer.borderWidth=2;scroll.layer.borderColor=UIColor.systemOrange.cgColor
        scroll.clipsToBounds=true
        scroll.addSubview(picture);scroll.contentSize=size
        view.addSubview(scroll)
        titleLabel.text="จัดใบหน้าในกรอบ\nลากเพื่อเลื่อน\nใช้สองนิ้วเพื่อซูม"
        titleLabel.textColor = .white;titleLabel.textAlignment = .center;titleLabel.numberOfLines=3
        titleLabel.font = .boldSystemFont(ofSize:16)
        view.addSubview(titleLabel)
        _=back;_=accept
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let box=view.safeAreaLayoutGuide.layoutFrame
        let side=min(box.height-24,box.width*0.49,348)
        let frame=CGRect(x:box.minX+box.width*0.31-side/2,y:box.midY-side/2,width:side,height:side)
        scroll.frame=frame;scroll.layer.cornerRadius=side/2
        let cx=box.minX+box.width*0.79
        titleLabel.frame=CGRect(x:cx-102,y:box.midY-110,width:204,height:89)
        accept.frame=CGRect(x:cx-85,y:box.midY+3,width:170,height:48)
        back.frame=CGRect(x:cx-76,y:box.midY+62,width:152,height:45)
        guard !framed,let im=image.cgImage else{return}
        framed=true
        let minZoom=side/min(image.size.width,image.size.height)
        scroll.minimumZoomScale=minZoom;scroll.maximumZoomScale=max(6,minZoom*12)
        center(CGRect(origin:.zero,size:image.size))
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let find=VNDetectFaceRectanglesRequest()
            try? VNImageRequestHandler(cgImage:im,options:[:]).perform([find])
            guard let face=find.results?.max(by:{$0.boundingBox.width<$1.boundingBox.width})?.boundingBox else{return}
            DispatchQueue.main.async { [weak self] in
                guard let self=self,!self.scroll.isDragging,!self.scroll.isZooming,!self.touched else{return}
                let size=self.image.size
                self.center(CGRect(x:face.minX*size.width,y:(1-face.maxY)*size.height,width:face.width*size.width,height:face.height*size.height))
            }
        }
    }
    private var touched=false
    func scrollViewWillBeginDragging(_ scrollView:UIScrollView){touched=true}
    func scrollViewWillBeginZooming(_ scrollView:UIScrollView,with view:UIView?){if scrollView.pinchGestureRecognizer?.state == .began {touched=true}}
    func viewForZooming(in scrollView:UIScrollView)->UIView? {picture}
    private func center(_ area:CGRect) {
        let side=scroll.bounds.width
        let z=(side/max(area.width,area.height)).clamped(scroll.minimumZoomScale,scroll.maximumZoomScale)
        scroll.zoomScale=z
        scroll.contentOffset=CGPoint(x:(area.midX*z-side/2).clamped(0,max(0,image.size.width*z-side)),
                                     y:(area.midY*z-side/2).clamped(0,max(0,image.size.height*z-side)))
    }
    private func saveCrop() {
        let fmt=UIGraphicsImageRendererFormat();fmt.scale=1
        let output=UIGraphicsImageRenderer(size:CGSize(width:256,height:256),format:fmt).image{context in
            let g=context.cgContext
            g.addEllipse(in:CGRect(x:0,y:0,width:256,height:256));g.clip()
            let scale=256/scroll.bounds.width
            g.scaleBy(x:scale,y:scale)
            g.translateBy(x:-scroll.contentOffset.x,y:-scroll.contentOffset.y)
            g.scaleBy(x:scroll.zoomScale,y:scroll.zoomScale)
            image.draw(at:.zero)
        }
        if let bytes=output.pngData() {commit?(bytes);dismiss(animated:true)}
    }
}
#endif
