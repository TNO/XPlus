/**
 * Copyright (c) 2024, 2026 TNO-ESI
 *
 * This program and the accompanying materials are made
 * available under the terms of the Eclipse Public License 2.0
 * which is available at https://www.eclipse.org/legal/epl-2.0/
 *
 * SPDX-License-Identifier: EPL-2.0
 */
package nl.esi.xtext.expressions.validation

import com.google.inject.Inject
import java.util.List
import nl.esi.xtext.expressions.expression.Expression
import nl.esi.xtext.expressions.expression.ExpressionAddition
import nl.esi.xtext.expressions.expression.ExpressionAnd
import nl.esi.xtext.expressions.expression.ExpressionConditional
import nl.esi.xtext.expressions.expression.ExpressionConstantBool
import nl.esi.xtext.expressions.expression.ExpressionConstantInt
import nl.esi.xtext.expressions.expression.ExpressionConstantReal
import nl.esi.xtext.expressions.expression.ExpressionConstantString
import nl.esi.xtext.expressions.expression.ExpressionDivision
import nl.esi.xtext.expressions.expression.ExpressionEnumLiteral
import nl.esi.xtext.expressions.expression.ExpressionEqual
import nl.esi.xtext.expressions.expression.ExpressionFunctionCall
import nl.esi.xtext.expressions.expression.ExpressionGeq
import nl.esi.xtext.expressions.expression.ExpressionGreater
import nl.esi.xtext.expressions.expression.ExpressionLeq
import nl.esi.xtext.expressions.expression.ExpressionLess
import nl.esi.xtext.expressions.expression.ExpressionMap
import nl.esi.xtext.expressions.expression.ExpressionMapRW
import nl.esi.xtext.expressions.expression.ExpressionMaximum
import nl.esi.xtext.expressions.expression.ExpressionMinimum
import nl.esi.xtext.expressions.expression.ExpressionMinus
import nl.esi.xtext.expressions.expression.ExpressionModulo
import nl.esi.xtext.expressions.expression.ExpressionMultiply
import nl.esi.xtext.expressions.expression.ExpressionNot
import nl.esi.xtext.expressions.expression.ExpressionNullCoalescing
import nl.esi.xtext.expressions.expression.ExpressionOr
import nl.esi.xtext.expressions.expression.ExpressionPackage
import nl.esi.xtext.expressions.expression.ExpressionPlus
import nl.esi.xtext.expressions.expression.ExpressionPower
import nl.esi.xtext.expressions.expression.ExpressionRecord
import nl.esi.xtext.expressions.expression.ExpressionRecordField
import nl.esi.xtext.expressions.expression.ExpressionSimpleTypeDecl
import nl.esi.xtext.expressions.expression.ExpressionSubtraction
import nl.esi.xtext.expressions.expression.ExpressionVector
import nl.esi.xtext.expressions.expression.FunctionDecl
import nl.esi.xtext.expressions.expression.NamedArgument
import nl.esi.xtext.expressions.expression.ParameterizedDecl
import nl.esi.xtext.expressions.expression.ParameterizedRef
import nl.esi.xtext.expressions.expression.VariableDecl
import nl.esi.xtext.types.BasicTypes
import nl.esi.xtext.types.types.Dimension
import nl.esi.xtext.types.types.TypeDecl
import nl.esi.xtext.types.types.TypeObject
import nl.esi.xtext.types.types.TypesFactory
import nl.esi.xtext.types.types.VectorTypeConstructor
import nl.esi.xtext.types.types.VectorTypeDecl
import org.eclipse.emf.ecore.EObject
import org.eclipse.emf.ecore.EReference
import org.eclipse.xtext.scoping.IScopeProvider
import org.eclipse.xtext.validation.Check

import static extension nl.esi.xtext.common.lang.utilities.EcoreUtil3.*
import static extension nl.esi.xtext.expressions.utilities.ExpressionsUtilities.*
import static extension nl.esi.xtext.types.utilities.TypeUtilities.*

/*
 * This class mainly captures the XPlus type system for expressions. Constraints are not formulated
 * in text here. Consult the document with the formal definition of the XPlus type system.
 */
class ExpressionValidator extends AbstractExpressionValidator {
	@Inject protected IScopeProvider scopeProvider
	
    static def boolean numeric(TypeObject t) {
        return t.subTypeOf(BasicTypes.getIntType(t)) || t.subTypeOf(BasicTypes.getRealType(t))
    }

   //Type checking
    @Check
    def checkUnusedTemplateVariable(FunctionDecl fd){
        for (tp: fd.typeParams){
            if(fd.params.findFirst[!type.genericsTypeParams.filter[it === tp].empty] === null){
               warning('''Generics type param «tp.name» not used ''',fd, ExpressionPackage.Literals.FUNCTION_DECL__TYPE_PARAMS, fd.typeParams.indexOf(tp))
            }
        }
   }
    
    //Type checking
    @Check
    def checkVariableDecl(VariableDecl vd){
        val lhs = vd?.variable?.type?.typeObject
        val rhs = vd?.expression?.typeOf
        if(lhs !== null && rhs !== null && !rhs.subTypeOf(lhs)){
            error('''Type mismatch: declared type '«lhs.typeName»' does not match the expected type '«rhs.typeName»' ''', ExpressionPackage.Literals.VARIABLE_DECL__VARIABLE)
        }
    }

    //Type checking
    @Check
    def checkRecordFieldDefaultValue(ExpressionRecordField rf) {
        val defaultExp = rf.defaultValue
        if (defaultExp === null) {
            return
        }
        if (!defaultExp.isAllowedDeclaredDefaultValue) {
            error('''Default value of a record field must be a constant expression''', rf, ExpressionPackage.Literals.EXPRESSION_RECORD_FIELD__DEFAULT_VALUE)
            return
        }
        val expType = defaultExp.typeOf
        val fieldType = rf.type?.typeObject
        if (expType !== null && fieldType !== null && !expType.subTypeOf(fieldType)) {
            error('''Type mismatch: default value does not conform to the declared type '«fieldType.typeName»' ''', rf, ExpressionPackage.Literals.EXPRESSION_RECORD_FIELD__DEFAULT_VALUE)
        }
    }

    //Type checking
    @Check
    def checkSimpleTypeDeclDefaultValue(ExpressionSimpleTypeDecl std) {
        val defaultExp = std.defaultValue
        if (defaultExp === null) {
            return
        }
        if (!defaultExp.isAllowedDeclaredDefaultValue) {
            error('''Default value of a simple type must be a constant expression''', std, ExpressionPackage.Literals.EXPRESSION_SIMPLE_TYPE_DECL__DEFAULT_VALUE)
            return
        }
        val expType = defaultExp.typeOf
        if (expType !== null && !expType.subTypeOf(std)) {
            error('''Type mismatch: default value does not conform to the declared type '«std.typeName»' ''', std, ExpressionPackage.Literals.EXPRESSION_SIMPLE_TYPE_DECL__DEFAULT_VALUE)
        }
    }

    /**
     * The declared default value of a {@code RecordField} or a {@code SimpleTypeDecl} must be a literal constant,
     * optionally negated (e.g. {@code -3}), so it cannot refer to variables, functions or other declarations:
     * both are copied as-is - with no evaluation context - whenever a default value is needed elsewhere, e.g. by
     * {@link nl.esi.xtext.expressions.utilities.ExpressionsUtilities#createDefaultValue} or
     * {@link nl.esi.xtext.expressions.utilities.ExpressionsUtilities#generateDefaultValue}.
     */
    private def boolean isAllowedDeclaredDefaultValue(Expression e) {
        return switch (e) {
            ExpressionConstantBool,
            ExpressionConstantInt,
            ExpressionConstantReal,
            ExpressionConstantString: true
            ExpressionMinus: e.sub.isAllowedDeclaredDefaultValue
            default: false
        }
    }
	
	//Type checking
	@Check
	def checkTypingExpression(Expression e){
		switch(e){
		    ExpressionEqual:{
		        val leftType = e.left.typeOf
		        val rightType = e.right.typeOf
		        if(leftType === null || rightType === null) {return}
		        if(leftType.identical(BasicTypes.anyType) || rightType.identical(BasicTypes.anyType)) {return}
                if(!leftType.synonym(rightType)){
                    error("Type mismatch: actual type does not match the expected type", ExpressionPackage.Literals.EXPRESSION_BINARY__LEFT)
                }
		    }
			ExpressionAnd |
			ExpressionOr : {
				val leftType = e.left.typeOf
				val rightType = e.right.typeOf
		
				if((leftType !== null) && !leftType.identical(BasicTypes.getBoolType(e))){ //use subtype instead!
					error("Type mismatch: expected type bool", ExpressionPackage.Literals.EXPRESSION_BINARY__LEFT)
				}
				if((rightType !== null) && !rightType.identical(BasicTypes.getBoolType(e))){
					error("Type mismatch: expected type bool", ExpressionPackage.Literals.EXPRESSION_BINARY__RIGHT)
				}
			}
			ExpressionNot: {
				val t = e.sub.typeOf
				if((t !== null) && !t.identical(BasicTypes.getBoolType(e))){
					error("Type mismatch: expected type bool", ExpressionPackage.Literals.EXPRESSION_UNARY__SUB)
				}
			}
			ExpressionLess |
			ExpressionGreater |
			ExpressionLeq |
			ExpressionGeq : {
				val leftType = e.left.typeOf
				val rightType = e.right.typeOf
		
				if(leftType === null || rightType === null) {return}
				if(!leftType.synonym(rightType)){
					error("Arguments must be of compatible types", e.eContainer, e.eContainingFeature)
					return
				}
				if(!leftType.synonym(BasicTypes.getIntType(e)) && !leftType.synonym(BasicTypes.getRealType(e))){
					error("Type mismatch: expected type int or real", ExpressionPackage.Literals.EXPRESSION_BINARY__LEFT)
				}
			}
			ExpressionAddition |
			ExpressionSubtraction |
			ExpressionMultiply |
			ExpressionDivision |
			ExpressionModulo |
			ExpressionPower |
			ExpressionMinimum |
			ExpressionMaximum: {
				val leftType = e.left.typeOf
				val rightType = e.right.typeOf
				if(leftType === null || rightType === null) {return}
				if(!leftType.synonym(rightType)){
					error("Arguments must be of compatible types", e.eContainer, e.eContainingFeature)
					return
				}
				if(e instanceof ExpressionModulo){
					if(!leftType.synonym(BasicTypes.getIntType(e))){
						error("Type mismatch: expected type int", ExpressionPackage.Literals.EXPRESSION_BINARY__LEFT)
					}
					return
				}
				if(e instanceof ExpressionAddition){
					if(!leftType.synonym(BasicTypes.getIntType(e)) && !leftType.synonym(BasicTypes.getRealType(e)) && !leftType.synonym(BasicTypes.getStringType(e))){
						error("Type mismatch: expected type int, real or string", ExpressionPackage.Literals.EXPRESSION_BINARY__LEFT)
				}
					return
				}
				if(!leftType.synonym(BasicTypes.getIntType(e)) && !leftType.synonym(BasicTypes.getRealType(e))){
					error("Type mismatch: expected type int or real", ExpressionPackage.Literals.EXPRESSION_BINARY__LEFT)
				}
				
			}
            ExpressionNullCoalescing: {
                val leftType = e.left.typeOf
                val rightType = e.right.typeOf
                if(leftType === null || rightType === null) {return}
                if(e.typeOf === null) {
                    error("Arguments must be of compatible types", e.eContainer, e.eContainingFeature)
                    return
                }
            }
			ExpressionConditional: {
                val leftType = e.left.typeOf
                val middleType = e.left.typeOf
                val rightType = e.right.typeOf
                if(leftType === null || middleType === null || rightType === null) {return}
                if(!leftType.identical(BasicTypes.getBoolType(e))) {
                    error("Type mismatch: expected type bool", ExpressionPackage.Literals.EXPRESSION_TERNARY__LEFT)
                }
                if(e.typeOf === null) {
                    error("Arguments must be of compatible types", e.eContainer, e.eContainingFeature)
                    return
                }
			}
			ExpressionMinus |
			ExpressionPlus : {
				val t = e.sub.typeOf
				if((t !== null) && !t.subTypeOf(BasicTypes.getIntType(e)) && !t.subTypeOf(BasicTypes.getRealType(e))){
					error("Type mismatch: expected type int or real", ExpressionPackage.Literals.EXPRESSION_UNARY__SUB)
				}
			}
			ExpressionRecord : {
				val recordType = e.recordTypeOf
				if (recordType === null) {
					if (e.type === null) {
						val container = e.eContainer
						val expected = e.expectedTypeOfAfterLinking
						val message = if (container instanceof ParameterizedRef || container instanceof NamedArgument)
							"Cannot infer the record type: 'rec' is not allowed as a function argument; specify the record type explicitly, e.g. Type{...}"
						else if (expected !== null)
							'''Cannot infer the record type: the expected type '«expected.typeName»' is not a record type'''
						else
							"Cannot infer the record type of 'rec'; use it where a record type is expected (e.g. a variable, record field or vector/map element of a record type), or specify the type explicitly"
						error(message, e, ExpressionPackage.Literals.EXPRESSION_RECORD__FIELDS)
					}
					return
				}
				val allFields = getAllFields(recordType)
				// Unresolved fields are reported by the linker; skip them here.
				val resolvedFields = e.fields.filter[recordField !== null && !recordField.eIsProxy && recordField.name !== null].toList
				for(f : resolvedFields){
				    val counter = resolvedFields.filter[r| r.recordField.name == f.recordField.name].size
				    if (counter > 1) {
				        error('Duplicated field name', e, ExpressionPackage.Literals.EXPRESSION_RECORD__FIELDS, e.fields.indexOf(f))
				    }
				    for(field : allFields) {
				        if (f.recordField.name == field.name){
				            //type checking
				            val expType = f.exp?.typeOf
				            if (expType !== null && !expType.subTypeOf(field.type.typeObject)){
				                error('Type mismatch', e, ExpressionPackage.Literals.EXPRESSION_RECORD__FIELDS, e.fields.indexOf(f))
				            }
				        }
				    }
				}
				// NOTE: fields that are omitted from the literal and have no declared default are intentionally
				// NOT reported as an error here, to stay backward compatible with existing models that rely on
				// partially-initialized records (omitted fields simply remain unresolved, e.g. null at evaluation time).
			}
			ExpressionMapRW : {
				val mapType = e.map.typeOf
				if(mapType === null) {return}
				if(!mapType.isMapType){
					error("Expression is not a map", ExpressionPackage.Literals.EXPRESSION_MAP_RW__MAP)
					return
				}
				val keyType = e.key.typeOf
				if(keyType !== null && !keyType.identical(mapType.keyType)){
					error("Type of expression does not conform to map key type", ExpressionPackage.Literals.EXPRESSION_MAP_RW__KEY)
				}
				if(e.value !== null){
					val valType = e.value.typeOf
					if(valType !== null && !valType.subTypeOf(mapType.valueType)){
						error("Type of expression does not conform to map value type", ExpressionPackage.Literals.EXPRESSION_MAP_RW__VALUE)
					}
				}
			}
			ExpressionMap : {
				if(e.typeAnnotation?.type !== null) {
					val mapType = e.typeAnnotation.type
					if(! mapType.isMapType){
						error("The type must be a map type", e.typeAnnotation, ExpressionPackage.Literals.TYPE_ANNOTATION__TYPE)
						return
					}
					//check the pairs
					val keyType = mapType.typeObject.keyType
					val valueType = mapType.typeObject.valueType
					for(p : e.pairs){
						val pairKeyType = p.key.typeOf
						val pairValueType = p.value.typeOf
						if(pairKeyType !== null && ! pairKeyType.identical(keyType)){
							error("Type of expression does not conform to map key type", p, ExpressionPackage.Literals.PAIR__KEY)
						}
						if(pairValueType !== null && ! pairValueType.subTypeOf(valueType)){
							error("Type of expression does not conform to map value type", p, ExpressionPackage.Literals.PAIR__VALUE)
						}
					}
				} else {
					// No annotation: the type is inferred bottom-up from the pairs or - for an empty literal -
					// top-down from the expected type. Function-call arguments are only resolvable after linking.
					val expected = e.expectedTypeOfAfterLinking
					if (expected !== null && expected.mapType) {
						for(p : e.pairs){
							val pairKeyType = p.key.typeOf
							val pairValueType = p.value.typeOf
							if(pairKeyType !== null && !pairKeyType.identical(expected.keyType)){
								error("Type of expression does not conform to map key type", p, ExpressionPackage.Literals.PAIR__KEY)
							}
							if(pairValueType !== null && !pairValueType.subTypeOf(expected.valueType)){
								error("Type of expression does not conform to map value type", p, ExpressionPackage.Literals.PAIR__VALUE)
							}
						}
					} else if(e.typeOf === null) {
						if (expected !== null) {
							error('''Cannot use a map literal here: the expected type '«expected.typeName»' is not a map type''', e, ExpressionPackage.Literals.EXPRESSION_MAP__PAIRS)
						} else if (e.pairs.empty) {
							error("Cannot infer the type of an empty map literal; add an explicit type annotation, e.g. <map<int,int>>{}", e, ExpressionPackage.Literals.EXPRESSION_MAP__PAIRS)
						} else if (e.pairs.forall[key.typeOf !== null && value.typeOf !== null]) {
							// The pairs' keys (resp. values) do not share a common type, so nothing could be inferred.
							// (If a pair is untyped, that pair reports its own error.)
							error("Cannot infer a common type for the map literal's keys/values; add an explicit type annotation", e, ExpressionPackage.Literals.EXPRESSION_MAP__PAIRS)
						}
					}
				}
			}
			ExpressionVector : {
				if(e.typeAnnotation?.type !== null) {
					val vectorType = e.typeAnnotation.type
					if(! isVectorType(vectorType)){
						error("The type must be a vector type", e.typeAnnotation, ExpressionPackage.Literals.TYPE_ANNOTATION__TYPE)
						return
					}
					val s = getFirstDimension(vectorType.typeObject)
					if(s > 0 && (e.elements.size != s)){
						error("Expected size of the vector is " + s, ExpressionPackage.Literals.EXPRESSION_VECTOR__ELEMENTS)
						return
					}
					//check the elements
					val expectedType = getBaseTypeToCheck(vectorType.typeObject)
					for(el : e.elements){
						val t = el.typeOf
						if(t !== null && !t.subTypeOf(expectedType))
							error("The element does not conform to the base type", ExpressionPackage.Literals.EXPRESSION_VECTOR__ELEMENTS, e.elements.indexOf(el))
					}
				} else {
					// No annotation: the type is inferred bottom-up from the elements or - for an empty literal -
					// top-down from the expected type. Function-call arguments are only resolvable after linking.
					val expected = e.expectedTypeOfAfterLinking
					if (expected !== null && expected.vectorType) {
						// Check against the expected type element by element, as for an annotated literal.
						val s = getFirstDimension(expected)
						if(s > 0 && (e.elements.size != s)){
							error("Expected size of the vector is " + s, ExpressionPackage.Literals.EXPRESSION_VECTOR__ELEMENTS)
							return
						}
						val expectedElementType = getBaseTypeToCheck(expected)
						for(el : e.elements){
							val t = el.typeOf
							if(t !== null && !t.subTypeOf(expectedElementType))
								error("The element does not conform to the base type", ExpressionPackage.Literals.EXPRESSION_VECTOR__ELEMENTS, e.elements.indexOf(el))
						}
					} else if(e.typeOf === null) {
						if (expected !== null) {
							error('''Cannot use a vector literal here: the expected type '«expected.typeName»' is not a vector type''', e, ExpressionPackage.Literals.EXPRESSION_VECTOR__ELEMENTS)
						} else if (e.elements.empty) {
							error("Cannot infer the type of an empty vector literal; add an explicit type annotation, e.g. <int[]>[]", e, ExpressionPackage.Literals.EXPRESSION_VECTOR__ELEMENTS)
						} else if (e.elements.forall[typeOf !== null]) {
							// The elements do not share a common type, so nothing could be inferred.
							// (If an element is untyped, that element reports its own error.)
							error("Cannot infer a common element type for the vector literal; add an explicit type annotation", e, ExpressionPackage.Literals.EXPRESSION_VECTOR__ELEMENTS)
						}
					}
				}
			}
            ExpressionFunctionCall: {
                if (e.function === null || e.function.name === null) {
                    error('''Function declaration not found. Name or number of args («e.args.size + e.namedArgs.size») is wrong''', e, ExpressionPackage.Literals.EXPRESSION_FUNCTION_CALL__FUNCTION)
                    return
                }
                // Argument count, names and types are checked for all ParameterizedRefs in checkParameterizedRefArguments.
                // Only continue if the arguments can be bound to the parameters.
                if (e.bindArguments(e.function) === null) {
                    return
                }
                // Generic type params are specific to FunctionDecl
                val ambiguousTypes = e.function.typeParams.filter[tp | tp.getActualFunctionTypes(e).size>1].toList
                val params = e.function.params
                for (var i = 0; i < params.size; i++) {
                    val param = params.get(i)
                    if (param.type.genericsTypeParams.exists[ambiguousTypes.contains(it)]) {
                        errorOnArgument(e, i, '''Function «e.function.name» generic type mismatch typeParam «param.name» resolving is ambiguous''')
                    }
                }
            }
		}
	}

    /**
     * Parameter names of a {@link ParameterizedDecl} must be unique, otherwise named arguments cannot be bound unambiguously.
     */
    @Check
    def checkDuplicateParameterNames(ParameterizedDecl decl) {
        checkForNameDuplicationsVerbose(decl.params, 'parameter', decl.EName + '.', null)
    }

    /**
     * Checks the arguments of a {@link ParameterizedRef} (e.g. an {@link ExpressionFunctionCall}, or a reference in an
     * inheriting language) against the parameters of the referenced {@link ParameterizedDecl}:
     * no duplicate named arguments, the number of arguments, known argument names, no named argument for a parameter
     * that is already bound by a positional argument, and the argument types.
     * Nothing is checked if the referenced declaration cannot be resolved (linking errors are reported elsewhere).
     */
    @Check
    def checkParameterizedRefArguments(ParameterizedRef ref) {
        val decl = ref.parameterizedDecl
        if (decl === null || decl.eIsProxy) {
            return
        }
        val kind = decl.declarationKind

        val duplicates = ref.namedArgs.groupBy[name].values.filter[size > 1].flatten.toList
        if (!duplicates.empty) {
            for (na : duplicates) {
                error('''Duplicate argument with name «na.name».''', ref, ExpressionPackage.Literals.PARAMETERIZED_REF__NAMED_ARGS, ref.namedArgs.indexOf(na))
            }
            return
        }

        val totalArgs = ref.args.size + ref.namedArgs.size
        if (totalArgs != decl.params.size) {
            error('''No «kind» «decl.EName» declared with «totalArgs» arguments.''', ref, ref.parameterizedDeclReference)
            return
        }

        val paramNames = decl.params.map[name]
        for (na : ref.namedArgs) {
            val paramIndex = paramNames.indexOf(na.name)
            if (paramIndex === -1) {
                error('''Unknown argument name «na.name» for «kind.toFirstLower» «decl.EName»''', ref, ExpressionPackage.Literals.PARAMETERIZED_REF__NAMED_ARGS, ref.namedArgs.indexOf(na))
                return
            }
            if (paramIndex < ref.args.size) {
                error('''Argument name «na.name» with index «paramIndex» has already been specified as numbered arg''', ref, ExpressionPackage.Literals.PARAMETERIZED_REF__NAMED_ARGS, ref.namedArgs.indexOf(na))
                return
            }
        }

        // All checks above passed, so every parameter is bound to exactly one argument
        val args = ref.bindArguments(decl)
        for (var i = 0; i < args.size; i++) {
            val param = decl.params.get(i)
            val arg = args.get(i)
            val paramType = param.type.inferActualType(arg)?.typeObject
            val argType = arg.typeOf
            if (argType !== null && !argType.subTypeOf(paramType)) {
                errorOnArgument(ref, i, '''«kind» «decl.EName» expects argument «param.name» to be of type «paramType.typeName».''')
            }
        }
    }

    /**
     * Returns the kind of parameterized declaration as used in validation messages, e.g. 'Function'.
     * Override in inheriting languages to provide a nicer name than the EClass name.
     */
    protected def String getDeclarationKind(ParameterizedDecl decl) {
        return if (decl instanceof FunctionDecl) 'Function' else decl.eClass.name
    }

    /**
     * Reports an error on the argument that is bound to parameter {@code paramIndex} of the referenced declaration:
     * the positional argument with that index, or otherwise the named argument with the parameter's name.
     */
    protected def void errorOnArgument(ParameterizedRef ref, int paramIndex, String message) {
        if (paramIndex < ref.args.size) {
            error(message, ref, ExpressionPackage.Literals.PARAMETERIZED_REF__ARGS, paramIndex)
            return
        }
        val paramName = ref.parameterizedDecl?.params?.get(paramIndex)?.name
        val namedArg = ref.namedArgs.findFirst[name == paramName]
        if (namedArg !== null) {
            error(message, ref, ExpressionPackage.Literals.PARAMETERIZED_REF__NAMED_ARGS, ref.namedArgs.indexOf(namedArg))
        } else {
            error(message, ref, ref.parameterizedDeclReference)
        }
    }
	
	static def getBaseTypeToCheck(TypeObject vt){
		var TypeDecl base
		var List<Dimension> dimensions
		if(vt instanceof VectorTypeDecl){
			base = vt.constructor.type
			dimensions = vt.constructor.dimensions
		}
		else{
			base = (vt as VectorTypeConstructor).type
			dimensions = (vt as VectorTypeConstructor).dimensions
		}
		
		if(dimensions.size == 1){
			base
		}
		else{
			var result = TypesFactory.eINSTANCE.createVectorTypeConstructor
			result.type = base
			for(i : 1..< dimensions.size){
				var newDimension = TypesFactory.eINSTANCE.createDimension
				newDimension.size = dimensions.get(i).size
				result.dimensions.add(newDimension)
			}
			result
		}
	}
	
	//Check some expressions for possible ambiguous types
	
	private def boolean isAmbigousType(EObject context, String typeName, EReference ref){
		var scopeElements = scopeProvider.getScope(context, ref).allElements.filter(od | (od.name.lastSegment == typeName) && (od.name.segmentCount == 1))	
		scopeElements.size > 1
	}
	
	//In order to avoid the code duplication below, the type can be made to refer
	//just to a type declaration and then via validation and scoping make sure that 
	//only the relevant types are bound.
	//For now this is not implemented
	@Check
	def checkDuplicatedEnumTypes(ExpressionEnumLiteral lit){
		if(isAmbigousType(lit, lit.type.name, ExpressionPackage.Literals.EXPRESSION_ENUM_LITERAL__TYPE))
			error('Several enum types with this name exist. Use an explicit interface name.', ExpressionPackage.Literals.EXPRESSION_ENUM_LITERAL__TYPE)
	}
	
	@Check
	def checkDuplicatedRecordTypes(ExpressionRecord er){
		if(er.type !== null && isAmbigousType(er, er.type.name, ExpressionPackage.Literals.EXPRESSION_RECORD__TYPE))
			error('Several record types with this name exist. Use an explicit interface name.', ExpressionPackage.Literals.EXPRESSION_RECORD__TYPE)
	}
	
	@Check
	def checkDeprecatedAtFunctionCall(ExpressionFunctionCall call) {
	    if (call?.function?.name == "at") {
	        warning("The 'at' function is deprecated and will be removed in the next version, please use the 'set' function instead.", ExpressionPackage.Literals.EXPRESSION_FUNCTION_CALL__FUNCTION)
	    }
	}
}