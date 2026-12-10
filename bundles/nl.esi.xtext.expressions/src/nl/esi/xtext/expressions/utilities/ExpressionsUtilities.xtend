/**
 * Copyright (c) 2024, 2026 TNO-ESI
 *
 * This program and the accompanying materials are made
 * available under the terms of the Eclipse Public License 2.0
 * which is available at https://www.eclipse.org/legal/epl-2.0/
 *
 * SPDX-License-Identifier: EPL-2.0
 */
package nl.esi.xtext.expressions.utilities

import java.util.ArrayList
import java.util.Collection
import java.util.List
import java.util.Map
import java.util.Set
import nl.esi.xtext.expressions.expression.Expression
import nl.esi.xtext.expressions.expression.ExpressionAddition
import nl.esi.xtext.expressions.expression.ExpressionAnd
import nl.esi.xtext.expressions.expression.ExpressionAny
import nl.esi.xtext.expressions.expression.ExpressionBinary
import nl.esi.xtext.expressions.expression.ExpressionBracket
import nl.esi.xtext.expressions.expression.ExpressionConditional
import nl.esi.xtext.expressions.expression.ExpressionConstantBool
import nl.esi.xtext.expressions.expression.ExpressionConstantInt
import nl.esi.xtext.expressions.expression.ExpressionConstantReal
import nl.esi.xtext.expressions.expression.ExpressionConstantString
import nl.esi.xtext.expressions.expression.ExpressionDivision
import nl.esi.xtext.expressions.expression.ExpressionEnumLiteral
import nl.esi.xtext.expressions.expression.ExpressionEqual
import nl.esi.xtext.expressions.expression.ExpressionFactory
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
import nl.esi.xtext.expressions.expression.ExpressionNEqual
import nl.esi.xtext.expressions.expression.ExpressionNot
import nl.esi.xtext.expressions.expression.ExpressionNullCoalescing
import nl.esi.xtext.expressions.expression.ExpressionNullLiteral
import nl.esi.xtext.expressions.expression.ExpressionOr
import nl.esi.xtext.expressions.expression.ExpressionPackage
import nl.esi.xtext.expressions.expression.ExpressionPlus
import nl.esi.xtext.expressions.expression.ExpressionPower
import nl.esi.xtext.expressions.expression.ExpressionRecord
import nl.esi.xtext.expressions.expression.ExpressionRecordAccess
import nl.esi.xtext.expressions.expression.ExpressionRecordField
import nl.esi.xtext.expressions.expression.ExpressionSimpleTypeDecl
import nl.esi.xtext.expressions.expression.ExpressionSubtraction
import nl.esi.xtext.expressions.expression.ExpressionVariable
import nl.esi.xtext.expressions.expression.ExpressionVector
import nl.esi.xtext.expressions.expression.Field
import nl.esi.xtext.expressions.expression.NamedArgument
import nl.esi.xtext.expressions.expression.Pair
import nl.esi.xtext.expressions.expression.ParameterizedDecl
import nl.esi.xtext.expressions.expression.ParameterizedRef
import nl.esi.xtext.expressions.expression.VariableDecl
import nl.esi.xtext.types.BasicTypes
import nl.esi.xtext.types.types.EnumTypeDecl
import nl.esi.xtext.types.types.GenericsTypeParam
import nl.esi.xtext.types.types.MapTypeConstructor
import nl.esi.xtext.types.types.MapTypeDecl
import nl.esi.xtext.types.types.RecordField
import nl.esi.xtext.types.types.RecordTypeDecl
import nl.esi.xtext.types.types.SimpleTypeDecl
import nl.esi.xtext.types.types.Type
import nl.esi.xtext.types.types.TypeObject
import nl.esi.xtext.types.types.TypeReference
import nl.esi.xtext.types.types.TypesFactory
import nl.esi.xtext.types.types.VectorTypeConstructor
import nl.esi.xtext.types.types.VectorTypeDecl
import nl.esi.xtext.types.utilities.TypeUtilities
import org.eclipse.emf.ecore.EObject
import org.eclipse.emf.ecore.EReference
import org.eclipse.emf.ecore.util.EcoreUtil

import static nl.esi.xtext.common.lang.utilities.EcoreUtil3.*

import static extension nl.esi.xtext.types.utilities.TypeUtilities.*
import static extension org.eclipse.emf.ecore.util.EcoreUtil.*

class ExpressionsUtilities {
    static extension val TypesFactory TYPES_FACTORY = TypesFactory.eINSTANCE
    static extension val ExpressionFactory EXPRESSION_FACTORY = ExpressionFactory.eINSTANCE

    def static Type asExprType(Type type) {
        return switch (type) {
            VectorTypeConstructor: createVectorTypeConstructor => [
                type = type.type
                dimensions += type.dimensions.copyAll
            ]
            MapTypeConstructor: createMapTypeConstructor => [
                type = type.type
                valueType = type.valueType.asExprType
            ]
            TypeReference: createTypeReference => [
                type = type.type
            ]
            default: throw new RuntimeException('Unsupported type: ' + type.typeName)
        }
    }

    /**
     * Returns the default value expression declared on {@code rf} (only {@link ExpressionRecordField}
     * instances - the subtype of {@code types::RecordField} introduced by this grammar - can have one),
     * or {@code null} if none was declared.
     */
    def static Expression getDefaultValueExpression(RecordField rf) {
        return rf instanceof ExpressionRecordField ? rf.defaultValue : null
    }

    /**
     * Returns the default value expression declared on {@code std} (only {@link ExpressionSimpleTypeDecl}
     * instances - the subtype of {@code types::SimpleTypeDecl} introduced by this grammar - can have one),
     * or {@code null} if none was declared.
     */
    def static Expression getDefaultValueExpression(SimpleTypeDecl std) {
        return std instanceof ExpressionSimpleTypeDecl ? std.defaultValue : null
    }

    /**
     * Returns a safe-to-attach copy of {@code declared} if it is non-{@code null} (i.e. a default value was
     * actually declared, be it on a {@code RecordField} or a {@code SimpleTypeDecl}), otherwise invokes
     * {@code fallback} to compute one. Shared by both {@code createDefaultValue} branches below so the
     * "declared-default-takes-precedence-else-compute" logic (and the defensive copy) is only written once.
     */
    private def static Expression useDeclaredOrCompute(Expression declared, ()=>Expression fallback) {
        return declared !== null ? EcoreUtil.copy(declared) : fallback.apply()
    }

    /**
     * Returns the hardcoded default literal (textual concrete syntax) for the built-in simple type named
     * {@code name} - {@code "int"} &#8594; {@code "0"}, {@code "real"} &#8594; {@code "0.0"},
     * {@code "bool"} &#8594; {@code "true"}, {@code "string"} &#8594; {@code "\"\""} - or {@code null} if
     * {@code name} is not one of those recognized built-in names. Single source of truth shared by
     * {@link #generateDefaultValue} and {@code ProposalHelper#createDefaultValue(TypeDecl, ...)}, both of
     * which otherwise fall back to a type-decl-specific default (e.g. recursing into the base type) when
     * {@code null} is returned.
     */
    def static String builtInDefaultLiteral(String name) {
        return switch (name) {
            case 'int': '0'
            case 'real': '0.0'
            case 'bool': 'true'
            case 'string': '""'
            default: null
        }
    }

    def static Expression createDefaultValue(TypeObject typeObj, (RecordField)=>Boolean filter) {
        return switch (typeObj) {
            SimpleTypeDecl: typeObj.defaultValueExpression.useDeclaredOrCompute [
                if (typeObj.name == 'int') {
                    createExpressionConstantInt
                } else if (typeObj.name == 'real') {
                    createExpressionConstantReal
                } else if (typeObj.name == 'bool') {
                    createExpressionConstantBool
                } else if (typeObj.name == 'string') {
                    createExpressionConstantString => [ value = "" ]
                } else if (typeObj.base !== null) {
                    typeObj.base.createDefaultValue(filter)
                } else {
                    // No declared default, no recognized built-in name and no base type to fall back on:
                    // default to an empty string rather than failing (e.g. ill-formed/incomplete models).
                    createExpressionConstantString => [ value = "" ]
                }
            ]

            EnumTypeDecl: createExpressionEnumLiteral => [
                type = typeObj
                typeObj.literals.head
            ]

            RecordTypeDecl: createExpressionRecord => [
                type = typeObj
                for(field: typeObj.allFields.filter[filter.apply(it)]) {
                    fields += createField => [
                        recordField = field
                        exp = field.defaultValueExpression.useDeclaredOrCompute[field.type.typeObject.createDefaultValue(filter)]
                    ]
                }
            ]

            VectorTypeDecl: typeObj.constructor.createDefaultValue(filter)
            VectorTypeConstructor: createExpressionVector => [
                typeAnnotation = createTypeAnnotation => [ type = typeObj.asExprType ]
            ]

            MapTypeDecl: typeObj.constructor.createDefaultValue(filter)
            MapTypeConstructor: createExpressionMap => [
                typeAnnotation = createTypeAnnotation => [ type = typeObj.asExprType ]
            ]
        }
    }
    
        //Type computation. No checking is performed. If the type cannot be determined, null is returned
    def static TypeObject typeOf(Expression e) {
        if(e === null) return null
        switch(e){
            ExpressionConstantBool |
            ExpressionAnd |
            ExpressionOr |
            ExpressionNot |
            ExpressionEqual |
            ExpressionNEqual |
            ExpressionLess |
            ExpressionGreater |
            ExpressionLeq |
            ExpressionGeq : BasicTypes.getBoolType(e)
            ExpressionConstantInt |
            ExpressionModulo : BasicTypes.getIntType(e)
            ExpressionConstantReal : BasicTypes.getRealType(e)
            ExpressionAddition |
            ExpressionSubtraction |
            ExpressionDivision | 
            ExpressionMultiply |
            ExpressionPower |
            ExpressionMinimum |
            ExpressionMaximum : inferTypeBinaryArithmetic(e)
            ExpressionMinus |
            ExpressionPlus : {
                val t = e.sub.typeOf
                if(t.subTypeOf(BasicTypes.getIntType(e)) || t.subTypeOf(BasicTypes.getRealType(e)))
                    t
                else
                    null
            }
            ExpressionVariable : e.variable?.type.typeObject
            ExpressionConstantString : BasicTypes.getStringType(e)
            ExpressionBracket : e.sub?.typeOf
            ExpressionEnumLiteral : e.type
            ExpressionNullLiteral : BasicTypes.getAnyType(e)
            ExpressionRecord : e.recordTypeOf
            ExpressionRecordAccess : e.field?.type?.typeObject
            ExpressionAny : BasicTypes.getAnyType(e)
            ExpressionFunctionCall : e.inferActualReturnType.typeObject
            // The type annotation ('<Type>') is optional on a vector/map literal (see Expression.xtext):
            // when omitted, the element type (resp. key/value types) is inferred from the literal's
            // elements/pairs instead - see #inferCommonType/#inferMapType below. For an EMPTY literal
            // there is nothing to infer from bottom-up, so #expectedTypeOf is consulted instead - the
            // top-down type known from wherever the literal is used (e.g. a VariableDecl's declared
            // type for 'int[] x = []'). Note this fallback is deliberately NOT used when elements/pairs
            // are non-empty but share no common type: in that case null must stay null so the "no common
            // type" validation error still fires, rather than silently accepting the expected type.
            // NOTE: the empty-literal fallback deliberately uses expectedTypeOf(e, false), i.e. WITHOUT the
            // function-call argument positions: resolving the called function (overload scope) needs the
            // argument types, so consulting the callee's parameter type here would be a cyclic link
            // resolution. The validator resolves the call-argument case after linking (see
            // #expectedTypeOfAfterLinking) and the overload scope treats such an argument as a wildcard.
            // The expected type is only accepted if it is a vector (resp. map) type.
            ExpressionVector : e.typeAnnotation?.type?.typeObject ?: (
                if (e.elements.empty) e.expectedTypeOf(false).onlyIf[vectorType] else e.elements.inferCommonType?.asTypeDecl?.vectorOf
            )
            ExpressionMap : e.typeAnnotation?.type?.typeObject ?: (
                if (e.pairs.empty) e.expectedTypeOf(false).onlyIf[mapType] else e.inferMapType
            )
            ExpressionMapRW : {
                val t = e.map.typeOf
                if(t !== null && t.mapType)
                    if(e.value !== null){
                        t
                    }else{
                        t.valueType
                    }
                else
                    null
            }
            ExpressionNullCoalescing: {
                e.left.typeOf.getCommonType(e.right.typeOf)
            }
            ExpressionConditional: {
                e.middle.typeOf.getCommonType(e.right.typeOf)
            }
        }
    }

    /**
     *  Resolve the actual return type
     */
    def static Type inferActualReturnType(ExpressionFunctionCall functionCall) {
        val returnType = functionCall.function.returnType
        val genericsTypeParams = getGenericsTypeParams(returnType)
        if (genericsTypeParams.empty) {
            return returnType
        }
        // Build a map from each generic type param to its resolved actual type
        val resolutionMap = newLinkedHashMap
        for (gtp : genericsTypeParams) {
            val resolved = gtp.getActualFunctionTypes(functionCall)
            if (resolved.size == 1) {
                // only resolve it if exactly one match is found
                resolutionMap.put(gtp, resolved.head)
            }
        }
        // Reconstruct the return type with generic params substituted
        return substituteGenerics(returnType, resolutionMap)
    }

    /**
     * Replace the template function param with the actual type
     */
    def static inferActualType(Type type, Expression arg){
        val genericsTypeParams = getGenericsTypeParams(type)
        if (genericsTypeParams.empty) {
            return type
        }
        val argType = arg.typeOf
        if (argType === null) return type
        val resolutionMap = newHashMap
        for (gtp : genericsTypeParams) {
            val matched = newLinkedHashSet
            collectMatchingTypes(type, argType, gtp, matched)
            if (matched.size == 1) {
                resolutionMap.put(gtp, matched.head.asType)
            }
        }
        return substituteGenerics(type, resolutionMap)
    }
    
    /**
     * Resolve the actual types of a generic type parameter from the arguments of a function call.
     * Both positional and named arguments are taken into account (see {@link #getFunctionArgs(ExpressionFunctionCall)}).
     */
    def static List<Type> getActualFunctionTypes(GenericsTypeParam type, ExpressionFunctionCall functionCall) {
        val result = newLinkedHashSet
        val args = functionCall.functionArgs
        val params = functionCall.function?.params ?: emptyList
        for (var i = 0; i < Math.min(args.size, params.size); i++) {
            val arg = args.get(i)
            if (arg !== null) {
                collectMatchingTypes(params.get(i).type, arg.typeOf, type, result)
            }
        }
        return result.map[asType].toList
    }

    def static List<Expression> getFunctionArgs(ExpressionFunctionCall efc){
        // don't validate here, that is part of the validator
        if (efc.function === null) {
            return List.of();
        }
        return getParameterArgs(efc, efc.function)
    }

    /**
     * Returns the single-valued, non-containment reference of {@code ref} that refers to a {@link ParameterizedDecl}
     * (e.g. {@code ExpressionFunctionCall.function}), or {@code null} if there is none.
     */
    def static EReference getParameterizedDeclReference(ParameterizedRef ref) {
        return ref.eClass.EAllReferences.findFirst[
            !containment && !many && ExpressionPackage.Literals.PARAMETERIZED_DECL.isSuperTypeOf(EReferenceType)
        ]
    }

    /**
     * Returns the {@link ParameterizedDecl} referred to by {@code ref} (possibly an unresolved proxy),
     * or {@code null} if it is not set.
     * @see #getParameterizedDeclReference(ParameterizedRef)
     */
    def static ParameterizedDecl getParameterizedDecl(ParameterizedRef ref) {
        val feature = ref.parameterizedDeclReference
        return feature === null ? null : ref.eGet(feature) as ParameterizedDecl
    }

    /**
     * Leniently maps the arguments of {@code ref} to the parameters of {@code decl}: positional arguments by index,
     * named arguments by name. Unbound parameters are padded with {@code null} and unknown named arguments are ignored;
     * the result may be longer than the parameter list if there are too many positional arguments.
     * Use {@link #bindArguments(ParameterizedRef, ParameterizedDecl)} to check whether the arguments match exactly.
     */
    def static List<Expression> getParameterArgs(ParameterizedRef ref, ParameterizedDecl decl){
        val result = new ArrayList(ref.args)
        val params = decl.params
        // Pad with nulls to match number of params
        while(result.size < params.size) {
            result.add(null)
        }

        // Build parameter name to index map for O(1) lookups
        val paramNameIndexMap = newLinkedHashMap
        for(var i = 0; i < params.size; i++) {
            paramNameIndexMap.put(params.get(i).name, i)
        }

        // Fill in named arguments
        for (na : ref.namedArgs){
            val ind = paramNameIndexMap.get(na.name)
            if (ind !== null){
                result.set(ind, na.arg)
            }
        }
        return result
    }

    /**
     * Binds the arguments of {@code ref} to the parameters of {@code decl}.
     * @see #bindArguments(ParameterizedDecl, List, List)
     */
    def static List<Expression> bindArguments(ParameterizedRef ref, ParameterizedDecl decl) {
        return bindArguments(decl, ref.args, ref.namedArgs)
    }

    /**
     * Strictly binds arguments to the parameters of {@code decl}: positional arguments by index, named arguments by name.
     * Returns the argument per parameter (in parameter order), or {@code null} if the arguments cannot be bound, i.e.
     * there are more positional arguments than parameters, a named argument does not match a parameter name,
     * a named argument refers to a parameter that is already bound, or a parameter remains unbound.
     * <p>
     * In contrast to {@link #getParameterArgs(ParameterizedRef, ParameterizedDecl)} this does not pad unbound parameters with
     * {@code null}, so it can be used to decide whether a declaration matches at all (e.g. overload resolution).
     */
    def static List<Expression> bindArguments(ParameterizedDecl decl, List<Expression> args, List<NamedArgument> namedArgs) {
        val paramNames = decl.params.map[name]
        if (args.size > paramNames.size) {
            return null
        }
        val List<Expression> result = newArrayList(args)
        while (result.size < paramNames.size) {
            result.add(null)
        }
        for (na : namedArgs) {
            val index = paramNames.indexOf(na.name)
            if (index < 0 || result.get(index) !== null) {
                return null
            }
            result.set(index, na.arg)
        }
        return result.contains(null) ? null : result
    }

    private def static TypeObject inferTypeBinaryArithmetic(ExpressionBinary e){
        val leftType = e.left.typeOf
        val rightType = e.right.typeOf
        switch(e){
            ExpressionAddition : {
                if(leftType.subTypeOf(BasicTypes.getIntType(e)) && rightType.subTypeOf(BasicTypes.getIntType(e))) return BasicTypes.getIntType(e)
                if(leftType.subTypeOf(BasicTypes.getRealType(e)) && rightType.subTypeOf(BasicTypes.getRealType(e))) return BasicTypes.getRealType(e)
                if(leftType.subTypeOf(BasicTypes.getStringType(e)) && rightType.subTypeOf(BasicTypes.getStringType(e))) return BasicTypes.getStringType(e)
                return null
            }
            ExpressionSubtraction |
            ExpressionDivision |
            ExpressionPower | 
            ExpressionMultiply |
            ExpressionMinimum |
            ExpressionMaximum : {
                if(leftType.subTypeOf(BasicTypes.getIntType(e)) && rightType.subTypeOf(BasicTypes.getIntType(e))) return BasicTypes.getIntType(e)
                if(leftType.subTypeOf(BasicTypes.getRealType(e)) && rightType.subTypeOf(BasicTypes.getRealType(e))) return BasicTypes.getRealType(e)
                return null
            }
            default : null
        }
    }

    /**
     * Folds the types of {@code expressions} (in order) through {@link TypeUtilities#getCommonType}, so the
     * result is a type every one of them is assignable to - or {@code null} if {@code expressions} is empty,
     * any of them has no determinable type, or they do not share a common type at all. Used to infer the
     * element type of an {@link ExpressionVector} (resp. key/value types of an {@link ExpressionMap}) whose
     * {@code typeAnnotation} was omitted - see {@link #typeOf}.
     */
    private def static TypeObject inferCommonType(List<Expression> expressions) {
        if (expressions.empty) return null
        return expressions.map[typeOf].reduce[t1, t2 | t1.getCommonType(t2)]
    }

    /**
     * Infers the type of an {@link ExpressionMap} with no {@code typeAnnotation} from its {@code pairs}:
     * the common type (see {@link #inferCommonType}) of all keys, resp. of all values. Returns {@code null}
     * if {@code pairs} is empty or either side has no common type.
     */
    private def static TypeObject inferMapType(ExpressionMap e) {
        val keyType = e.pairs.map[key].inferCommonType
        val valueType = e.pairs.map[value].inferCommonType
        if (keyType === null || valueType === null) return null
        return mapOf(keyType.asTypeDecl, valueType.asTypeDecl)
    }

    /**
     * The record type of {@code e}: its explicit {@code type}, or - for a type-less {@code rec { ... }}
     * literal - the record type expected from the position it occurs in (see {@link #expectedTypeOf}).
     * Returns {@code null} if neither is available.
     */
    def static RecordTypeDecl recordTypeOf(ExpressionRecord e) {
        if (e.type !== null) return e.type
        val expected = e.expectedTypeOf(false)
        return if (expected instanceof RecordTypeDecl) expected else null
    }

    /**
     * Returns the type expected of {@code e} from the position it occurs in - the "top-down" type known
     * from {@code e}'s container, independent of {@code e}'s own content - or {@code null} if {@code e}
     * occurs in a position with no statically known expected type (e.g. a plain operand of a binary
     * expression, where either side could in principle be any type).
     * <p>
     * Used by {@link #typeOf} as a last-resort fallback for an EMPTY {@link ExpressionVector}/
     * {@link ExpressionMap} with no {@code typeAnnotation} (e.g. {@code int[] x = []}): there is nothing
     * to infer bottom-up from zero elements/pairs, so the expected type - coming from wherever the
     * literal is actually used - is the only type information available at all.
     * <p>
     * Covers the positions where this situation can actually arise: a {@link VariableDecl}'s initializer,
     * a declared default value ({@code ExpressionRecordField}/{@code ExpressionSimpleTypeDecl}), a
     * {@link Field}'s value inside a record literal, a {@link Pair}'s key/value inside an explicitly
     * annotated map literal, an element inside an explicitly annotated vector literal, and a (non-generic)
     * function call argument.
     * <p>
     * Deliberately does NOT recurse into a not-yet-typed sibling element/pair to find the expected type
     * (e.g. inferring an empty vector's type from a sibling vector's own inferred - rather than
     * explicitly annotated - type): doing so could cycle back into computing {@code e}'s own type, since
     * that sibling's inference may in turn depend on {@code e}.
     */
    def static TypeObject expectedTypeOf(Expression e) {
        expectedTypeOf(e, true)
    }

    /**
     * Expected type of {@code e} including function-call argument positions. Only safe to call
     * <em>after</em> linking (e.g. from the validator), never from {@link #typeOf} or a scope provider.
     */
    def static TypeObject expectedTypeOfAfterLinking(Expression e) {
        expectedTypeOf(e, true)
    }

    /**
     * Call-safe expected type of {@code e}: like {@link #expectedTypeOfAfterLinking} but function-call argument
     * positions yield {@code null}. This is exactly what {@link #typeOf} and {@link #recordTypeOf} can rely on
     * while linking, so it decides whether a type-less {@code rec}/{@code vec []}/{@code map {}} resolves at
     * a position (used e.g. by content assist to choose between the type-less and the explicit forms).
     */
    def static TypeObject expectedTypeOfWithoutCalls(Expression e) {
        expectedTypeOf(e, false)
    }

    private def static TypeObject onlyIf(TypeObject t, (TypeObject)=>Boolean predicate) {
        if (t !== null && predicate.apply(t)) t else null
    }

    /**
     * Contributes expected types for expression positions defined by derived languages (e.g. the
     * right-hand side of an assignment action). Register with {@link #registerExpectedTypeContributor}.
     */
    interface ExpectedTypeContributor {
        /**
         * @return the type expected of {@code e} given its {@code container}, or {@code null} if this
         * contributor does not know the position. Must be call-safe and cycle-safe: never call
         * {@link ExpressionsUtilities#typeOf} on {@code e} or on expressions that depend on it.
         */
        def TypeObject expectedType(EObject container, Expression e)
    }

    static val List<ExpectedTypeContributor> EXPECTED_TYPE_CONTRIBUTORS = new java.util.concurrent.CopyOnWriteArrayList

    def static void registerExpectedTypeContributor(ExpectedTypeContributor contributor) {
        if (!EXPECTED_TYPE_CONTRIBUTORS.contains(contributor)) EXPECTED_TYPE_CONTRIBUTORS.add(contributor)
    }

    /**
     * @param allowCalls whether function-call arguments may supply the expected type. Must be {@code false}
     * when called while linking/typing (rec and empty vec/map literals): resolving the called function
     * (overload scope) needs the argument types, so using the callee's parameter type would be cyclic.
     */
    private def static TypeObject expectedTypeOf(Expression e, boolean allowCalls) {
        if (e === null) return null
        return switch (container : e.eContainer) {
            ExpressionBracket case container.sub === e:
                container.expectedTypeOf(allowCalls)

            ExpressionConditional case container.middle === e || container.right === e:
                container.expectedTypeOf(allowCalls)

            ExpressionNullCoalescing case container.right === e:
                container.expectedTypeOf(allowCalls)

            ExpressionMapRW case container.key === e || container.value === e: {
                val mapType = container.map.typeOf
                if (mapType === null || !mapType.mapType) null
                else if (container.key === e) mapType.keyType
                else mapType.valueType
            }

            VariableDecl case container.expression === e:
                container.variable?.type?.typeObject

            ExpressionRecordField case container.defaultValue === e:
                container.type?.typeObject

            ExpressionSimpleTypeDecl case container.defaultValue === e:
                container

            Field case container.exp === e:
                container.recordField?.type?.typeObject

            Pair case container.eContainer instanceof ExpressionMap: {
                val map = container.eContainer as ExpressionMap
                // Explicit annotation first, else the map's own expected type (top-down only, no cycle)
                val mapType = map.typeAnnotation?.type?.typeObject ?: map.expectedTypeOf(allowCalls)
                if (mapType === null || !mapType.mapType) null
                else if (container.value === e) mapType.valueType
                else if (container.key === e) mapType.keyType
                else null
            }

            ExpressionVector case container.elements.contains(e): {
                val vectorType = container.typeAnnotation?.type?.typeObject ?: container.expectedTypeOf(allowCalls)
                if (vectorType !== null && vectorType.vectorType) vectorType.elementType else null
            }

            ParameterizedRef case allowCalls && container.args.contains(e): {
                val decl = container.parameterizedDecl
                val idx = container.args.indexOf(e)
                if (decl !== null && !decl.eIsProxy && idx >= 0 && idx < decl.params.size) {
                    val paramType = decl.params.get(idx).type
                    if (paramType.genericsTypeParams.empty) paramType.typeObject else null
                } else null
            }

            NamedArgument case allowCalls && container.arg === e && container.eContainer instanceof ParameterizedRef: {
                val decl = (container.eContainer as ParameterizedRef).parameterizedDecl
                if (decl !== null && !decl.eIsProxy) {
                    val paramIdx = decl.params.map[name].indexOf(container.name)
                    if (paramIdx >= 0) {
                        val paramType = decl.params.get(paramIdx).type
                        if (paramType.genericsTypeParams.empty) paramType.typeObject else null
                    } else null
                } else null
            }

            default: {
                val c = container
                var TypeObject result = null
                for (contributor : EXPECTED_TYPE_CONTRIBUTORS) {
                    if (result === null && c !== null) result = contributor.expectedType(c, e)
                }
                result
            }
        }
    }

    def static List<GenericsTypeParam> getGenericsTypeParams(Type type) {
        val seen = newLinkedHashSet
        val result = newLinkedHashSet
        collect(type, GenericsTypeParam, seen, result)
        return result.toList
    }

    private def static <T extends EObject> void collect(EObject object, Class<T> clazz, Set<EObject> seen, Collection<T> result) {
        if( object === null) {
            return
        }
        if (clazz.isInstance(object)) {
            result.add(clazz.cast(object))
            return
        }
        if (seen.add(object)){
            object.eContents.forEach[collect(it, clazz, seen, result)]
            object.eCrossReferences.forEach[collect(it, clazz, seen, result)]
        }
    }

    /**
     * Recursively substitute generic type parameters in a type structure.
     */
    private def static Type substituteGenerics(Type targetType, Map<GenericsTypeParam, Type> resolutionMap) {
        if (targetType === null) return null
        return switch (targetType) {
            VectorTypeConstructor: createVectorTypeConstructor => [
                val substituteType = resolutionMap.get(targetType.type)
                type = substituteGenerics(targetType.typeObject.elementType.asType, resolutionMap).type
                if(substituteType.isVectorType) {
                    dimensions += substituteType.dimensions.copyAll
                }
                dimensions += targetType.dimensions.copyAll
            ]
            MapTypeConstructor: createMapTypeConstructor => [
                type = substituteGenerics(targetType.typeObject.keyType.asType, resolutionMap).type
                valueType = substituteGenerics(targetType.typeObject.valueType.asType, resolutionMap).asExprType
            ]
            TypeReference: {
                // resolve generics or just the original type decl
                return resolutionMap.getOrDefault(targetType.type,targetType)
            }
            default:
               targetType
        }
    }

    /**
     * Recursively walk the declared parameter type and the actual argument type in parallel,
     * collecting actual types that correspond to the given generic type parameter.
     */
    private def static void collectMatchingTypes(Type declaredType, TypeObject actualType, GenericsTypeParam genParam, Set<TypeObject> result) {
        if (declaredType === null || actualType === null) {
            return
        }
        if (declaredType.isMapType && actualType.isMapType) {
            collectMatchingTypes(declaredType.typeObject.keyType.asType, actualType.keyType, genParam, result)
            collectMatchingTypes(declaredType.typeObject.valueType.asType, actualType.valueType, genParam, result)
        } else if (declaredType.isVectorType && actualType.isVectorType) {
            collectMatchingTypes(declaredType.typeObject.elementType.asType, actualType.elementType, genParam, result)
        } else if (declaredType.type == genParam) {
            result.add(actualType)
        }
    }

    /**
     * Renders a declared default value expression (as allowed by the validator, i.e. a constant literal,
     * optionally negated - see {@code ExpressionValidator#isAllowedDeclaredDefaultValue}) to the textual
     * concrete syntax used by {@link #generateDefaultValue}. Returns {@code ""} for anything else, so this
     * stays a safe fallback even if an invalid model (e.g. with validation errors) is generated regardless.
     * <p>
     * Public (not just used internally by {@link #generateDefaultValue}) so other text-generation code -
     * e.g. {@link ProposalHelper} - can render a declared default consistently without duplicating this logic.
     */
    def static CharSequence serializeDeclaredDefaultValue(Expression e) {
        return switch (e) {
            ExpressionConstantBool: e.value.toString
            ExpressionConstantInt: e.value.toString
            ExpressionConstantReal: e.value.toString
            ExpressionConstantString: '''"«e.value.replace("\\", "\\\\").replace("\"", "\\\"")»"'''
            ExpressionMinus: '''-«serializeDeclaredDefaultValue(e.sub)»'''
            default: ""
        }
    }

    // This text-generation path is used for other target languages. Field/type defaults declared in the
    // model (RecordField.defaultValue, SimpleTypeDecl.defaultValue) are always constant expressions (this
    // is enforced by the validator), so they can be rendered directly via #serializeDeclaredDefaultValue;
    // only when no default was declared do we fall back to the type's hardcoded/recursive default below.
    def static CharSequence generateDefaultValue(TypeObject t, (RecordField)=>Boolean filter) {
        switch (t) {
            SimpleTypeDecl: {
                val declared = t.defaultValueExpression
                if (declared !== null) return declared.serializeDeclaredDefaultValue
                val literal = builtInDefaultLiteral(t.name)
                if (literal !== null) return literal
                if(t.base !== null) return generateDefaultValue(t.base, filter)
                ""
            }
            EnumTypeDecl: serialize(t) + "::" + t.literals.get(0).name
            RecordTypeDecl: '''«serialize(t)»{«FOR f : TypeUtilities::getAllFields(t).filter[filter.apply(it)] SEPARATOR ', '»«f.name» = «f.defaultValueExpression !== null ? f.defaultValueExpression.serializeDeclaredDefaultValue : generateDefaultValue(f.type.typeObject, filter)»«ENDFOR»}'''
            VectorTypeDecl: '''<«serialize(t)»>[]'''
            VectorTypeConstructor: '''<«serialize(t)»>[]'''
            MapTypeDecl: '''<«serialize(t)»>{}'''
            MapTypeConstructor: '''<«serialize(t)»>{}'''
            default:
                ""
        }
    }
}