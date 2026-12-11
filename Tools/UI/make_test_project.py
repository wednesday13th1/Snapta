"""Create an isolated XCTest host project; never install over com.snapta.app."""
from pathlib import Path
import subprocess, plistlib
import argparse
parser=argparse.ArgumentParser();parser.add_argument('--source-root');parser.add_argument('--output',default='/tmp/SnaptaUIQA');args=parser.parse_args()
root=Path(__file__).resolve().parents[2]
source=Path(args.source_root).resolve() if args.source_root else root/'Snapta' 
out=Path(args.output);out.mkdir(exist_ok=True)
proj=out/'SnaptaUIQA.xcodeproj';proj.mkdir(exist_ok=True)
xml=out/'project.xml';subprocess.run(['plutil','-convert','xml1','-o',str(xml),str(root/'Snapta.xcodeproj/project.pbxproj')],check=True)
p=plistlib.loads(xml.read_bytes());o=p['objects']
o['A00000000000000000000002']['path']=str(source)
for value in o.values():
 if value.get('isa')=='XCBuildConfiguration' and 'PRODUCT_BUNDLE_IDENTIFIER' in value.get('buildSettings',{}):value['buildSettings']['PRODUCT_BUNDLE_IDENTIFIER']='com.snapta.uiqa'
def add(n,value):
 key=f'B{n:023X}';o[key]=value;return key
product=add(1,dict(isa='PBXFileReference',explicitFileType='wrapper.cfbundle',path='SnaptaUITests.xctest',sourceTree='BUILT_PRODUCTS_DIR'))
group=add(2,dict(isa='PBXFileSystemSynchronizedRootGroup',path=str(root/'Tests/UI'),sourceTree='<group>'))
sources=add(3,dict(isa='PBXSourcesBuildPhase',buildActionMask=2147483647,files=[],runOnlyForDeploymentPostprocessing=0))
frameworks=add(4,dict(isa='PBXFrameworksBuildPhase',buildActionMask=2147483647,files=[],runOnlyForDeploymentPostprocessing=0))
configs=[]
for n,name in [(5,'Debug'),(6,'Release')]:
 configs.append(add(n,dict(isa='XCBuildConfiguration',name=name,buildSettings=dict(GENERATE_INFOPLIST_FILE='YES',PRODUCT_BUNDLE_IDENTIFIER='com.snapta.uiqa.uitests',PRODUCT_NAME='$(TARGET_NAME)',SWIFT_VERSION='5.0',IPHONEOS_DEPLOYMENT_TARGET='17.0',TARGETED_DEVICE_FAMILY='1',TEST_TARGET_NAME='Snapta',CODE_SIGNING_ALLOWED='NO'))))
cl=add(7,dict(isa='XCConfigurationList',buildConfigurations=configs,defaultConfigurationIsVisible=0,defaultConfigurationName='Debug'))
proxy=add(8,dict(isa='PBXContainerItemProxy',containerPortal=p['rootObject'],proxyType=1,remoteGlobalIDString='A00000000000000000000008',remoteInfo='Snapta'))
dep=add(9,dict(isa='PBXTargetDependency',target='A00000000000000000000008',targetProxy=proxy))
target=add(10,dict(isa='PBXNativeTarget',buildConfigurationList=cl,buildPhases=[sources,frameworks],buildRules=[],dependencies=[dep],fileSystemSynchronizedGroups=[group],name='SnaptaUITests',productName='SnaptaUITests',productReference=product,productType='com.apple.product-type.bundle.ui-testing'))
o[p['rootObject']]['targets'].append(target);o['A00000000000000000000003']['children'].append(group);o['A00000000000000000000004']['children'].append(product)
(proj/'project.pbxproj').write_bytes(plistlib.dumps(p))
scheme=proj/'xcshareddata/xcschemes';scheme.mkdir(parents=True,exist_ok=True)
(scheme/'SnaptaUIQA.xcscheme').write_text(f'''<?xml version="1.0" encoding="UTF-8"?><Scheme LastUpgradeVersion="2710" version="1.3"><BuildAction><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="YES"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="A00000000000000000000008" BuildableName="Snapta.app" BlueprintName="Snapta" ReferencedContainer="container:SnaptaUIQA.xcodeproj"/></BuildActionEntry></BuildActionEntries></BuildAction><TestAction buildConfiguration="Debug" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="SnaptaUITests.xctest" BlueprintName="SnaptaUITests" ReferencedContainer="container:SnaptaUIQA.xcodeproj"/></TestableReference></Testables></TestAction></Scheme>''')
print(proj)
